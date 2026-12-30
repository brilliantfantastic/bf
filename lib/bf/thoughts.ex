defmodule BrilliantFantastic.Thoughts do
  @moduledoc """
  Thoughts: short messages by an admin whose copy of record lives on the site.

  They're stored in Postgres. The pages are only routed where
  `config :bf, :thoughts_enabled` is true. The reading functions are for
  the public pages, so they leave out deleted Thoughts and Echoes that
  aren't published. `publish/2` is how the composer saves a new one, and
  `delete_thought/1` how an admin takes one down.
  """
  import Ecto.Query

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts.{Draft, Echo, Thought}
  alias BrilliantFantastic.Thoughts.Workers

  @platforms ~w(bluesky linkedin)
  # Echoes that may be on their platform, or couldn't be deleted from it.
  @deletable [:published, :uncertain, :delete_failed]
  @platform_names %{"bluesky" => "Bluesky", "linkedin" => "LinkedIn"}

  @doc "Whether the Thoughts pages are on."
  @spec enabled?() :: boolean()
  def enabled?, do: Application.get_env(:bf, :thoughts_enabled, false)

  @doc "All Thoughts, newest first."
  @spec list() :: [Thought.t()]
  def list do
    not_deleted() |> order_by(desc: :number) |> preload(^preloads()) |> Repo.all()
  end

  @doc "The newest `count` Thoughts."
  @spec recent(non_neg_integer()) :: [Thought.t()]
  def recent(count) do
    not_deleted()
    |> order_by(desc: :number)
    |> limit(^count)
    |> preload(^preloads())
    |> Repo.all()
  end

  @doc "Finds a Thought by its number, or returns nil."
  @spec get_by_number(integer()) :: Thought.t() | nil
  def get_by_number(number) do
    not_deleted() |> Repo.get_by(number: number) |> Repo.preload(preloads())
  end

  @doc "The whole chain of follow-ups a Thought belongs to, oldest first."
  @spec chain(Thought.t()) :: [Thought.t()]
  def chain(thought) do
    root = root(thought)
    [root | follow_ups(root)]
  end

  @doc """
  Groups Thoughts into chains, each oldest first, with the chain holding the
  newest Thought first. A Thought with no follow-ups is a chain of one.
  """
  @spec chains([Thought.t()]) :: [[Thought.t()]]
  def chains(thoughts) do
    by_id = Map.new(thoughts, &{&1.id, &1})

    thoughts
    |> Enum.group_by(&root_id(&1, by_id))
    |> Map.values()
    |> Enum.map(fn chain -> Enum.sort_by(chain, & &1.number) end)
    |> Enum.sort_by(fn chain -> List.last(chain).number end, :desc)
  end

  @doc "The Thought that follows up on this one, if any."
  @spec follow_up(Thought.t()) :: Thought.t() | nil
  def follow_up(thought) do
    not_deleted()
    |> where(follows_id: ^thought.id)
    |> order_by(:number)
    |> limit(1)
    |> preload(^preloads())
    |> Repo.one()
  end

  @doc "The Thought published just after this one, if any."
  @spec newer(Thought.t()) :: Thought.t() | nil
  def newer(thought) do
    not_deleted()
    |> where([t], t.number > ^thought.number)
    |> order_by(:number)
    |> limit(1)
    |> Repo.one()
  end

  @doc "The Thought published just before this one, if any."
  @spec older(Thought.t()) :: Thought.t() | nil
  def older(thought) do
    not_deleted()
    |> where([t], t.number < ^thought.number)
    |> order_by(desc: :number)
    |> limit(1)
    |> Repo.one()
  end

  ## Publishing

  @doc "The platforms a Thought can be echoed to."
  @spec platforms() :: [String.t()]
  def platforms, do: @platforms

  @doc "A platform's name as people write it: `\"bluesky\"` is Bluesky."
  @spec platform_name(String.t()) :: String.t()
  def platform_name(platform), do: Map.get(@platform_names, platform, platform)

  @doc """
  The number the next Thought gets. Deleted Thoughts keep their numbers,
  because their addresses answer 410.
  """
  @spec next_number() :: pos_integer()
  def next_number do
    Repo.one(from t in Thought, select: coalesce(max(t.number), 0)) + 1
  end

  @doc """
  The platforms the newest Thought was echoed to, whatever became of its
  Echoes, or `nil` when there's no Thought yet.
  """
  @spec last_platforms() :: [String.t()] | nil
  def last_platforms do
    query =
      from t in not_deleted(),
        order_by: [desc: t.number],
        limit: 1,
        preload: [echoes: ^from(e in Echo, select: [:id, :thought_id, :platform])]

    case Repo.one(query) do
      nil -> nil
      thought -> Enum.map(thought.echoes, & &1.platform)
    end
  end

  @doc """
  Publishes a Thought: saves it with the next number, live on the site at
  once, and creates a `pending` Echo and its `Workers.Echo` job for each
  platform, all in one transaction.

  `attrs` are the Thought's `:body` (required), and its `:link_card` and
  `:images`, if any. `:follows_id` makes it a follow-up: it follows the
  last Thought in that one's chain (see `to_follow/1`), or nothing when
  that Thought was deleted in the meantime.

  ## Options

    * `:draft`: the draft it was written as, deleted in the same
      transaction
  """
  @spec publish(map(), [String.t()], keyword()) ::
          {:ok, Thought.t()} | {:error, Ecto.Changeset.t()}
  def publish(attrs, platforms, opts \\ []) do
    follows = attrs[:follows_id] && to_follow(attrs.follows_id)

    attrs =
      attrs
      |> Map.take([:body, :link_card, :images])
      |> Map.merge(%{
        number: next_number(),
        published_at: DateTime.utc_now(:second)
      })

    Repo.transact(fn ->
      with {:ok, thought} <-
             %Thought{follows_id: follows && follows.id}
             |> Thought.changeset(attrs)
             |> validate_something_to_say()
             |> Repo.insert(),
           {:ok, echoes} <- create_echoes(thought, Enum.filter(@platforms, &(&1 in platforms))),
           :ok <- delete_draft(opts[:draft]) do
        {:ok, %{thought | echoes: echoes}}
      end
    end)
  end

  @doc """
  The Thought a follow-up to this one follows: the last in its chain, so
  a chain stays one line. Takes a Thought's id. Nil when it's deleted or
  there's none.
  """
  @spec to_follow(integer()) :: Thought.t() | nil
  def to_follow(id) do
    case not_deleted() |> Repo.get(id) |> Repo.preload(preloads()) do
      nil -> nil
      thought -> thought |> follow_ups() |> List.last(thought)
    end
  end

  @doc """
  The published Echo on `platform` of the Thought this one follows up on,
  or nil: a follow-up's Echo continues it there.
  """
  @spec followed_echo(Thought.t(), String.t()) :: Echo.t() | nil
  def followed_echo(%Thought{follows_id: nil}, _platform), do: nil

  def followed_echo(%Thought{follows_id: follows_id}, platform) do
    Repo.one(
      from e in Echo,
        where: e.thought_id == ^follows_id and e.platform == ^platform and e.state == :published,
        limit: 1
    )
  end

  ## Drafts

  @doc "Every draft, the one changed most recently first."
  @spec list_drafts() :: [Draft.t()]
  def list_drafts, do: Draft |> order_by(desc: :updated_at, desc: :id) |> Repo.all()

  @doc "A draft by id, or nil."
  @spec get_draft(integer() | String.t()) :: Draft.t() | nil
  def get_draft(id), do: Repo.get(Draft, id)

  @doc """
  Saves what the composer has as a draft: a new one when `draft` is nil.
  `attrs` are the draft's `:body`, `:images`, `:link_card` and
  `:platforms`, and `:follows_id` the Thought it follows up on, or nil.
  """
  @spec save_draft(Draft.t() | nil, map()) :: {:ok, Draft.t()} | {:error, Ecto.Changeset.t()}
  def save_draft(draft, attrs) do
    {follows_id, attrs} = Map.pop(attrs, :follows_id)

    (draft || %Draft{})
    |> Draft.changeset(attrs)
    |> Ecto.Changeset.put_change(:follows_id, follows_id)
    |> Repo.insert_or_update()
  end

  @doc """
  Throws a draft away, with a `Workers.DeleteMedia` job for its photos,
  in one transaction.
  """
  @spec discard_draft(Draft.t()) :: :ok
  def discard_draft(%Draft{id: id}) do
    {:ok, :ok} = Repo.transact(fn -> discard(id) end)
    :ok
  end

  # The photos are the deleted row's, so they're the draft's as last saved.
  defp discard(id) do
    case Repo.delete_all(from(d in Draft, where: d.id == ^id, select: d)) do
      {1, [draft]} -> with :ok <- delete_media(draft), do: {:ok, :ok}
      {0, []} -> {:ok, :ok}
    end
  end

  # A draft already gone, published or discarded in another tab, is fine.
  defp delete_draft(nil), do: :ok

  defp delete_draft(%Draft{id: id}) do
    Repo.delete_all(where(Draft, id: ^id))
    :ok
  end

  ## Deleting

  @doc """
  Deletes a Thought: it's marked deleted, so it leaves the stream, the
  home page, the feed and the sitemap at once, and its page answers 410.
  Its number is never used again. Its follow-ups stay up, no longer
  following it. Each of its Echoes not deleted already is `deleting`, with
  a `Workers.DeleteEcho` job to take it off its platform, and a
  `Workers.DeleteMedia` job deletes its files from Tigris. All in one
  transaction. The Thought keeps its media keys.
  """
  @spec delete_thought(Thought.t()) ::
          {:ok, Thought.t()} | {:error, :already_deleted | Ecto.Changeset.t()}
  def delete_thought(%Thought{deleted_at: nil} = thought) do
    thought = Repo.preload(thought, :echoes, force: true)

    Repo.transact(fn ->
      with {:ok, deleted} <-
             thought
             |> Ecto.Changeset.change(deleted_at: DateTime.utc_now(:second))
             |> Repo.update(),
           {_count, _rows} <-
             Repo.update_all(where(Thought, follows_id: ^thought.id), set: [follows_id: nil]),
           {:ok, echoes} <- delete_echoes(Enum.reject(thought.echoes, &(&1.state == :deleted))),
           :ok <- delete_media(thought) do
        {:ok, {deleted, echoes}}
      end
    end)
    |> case do
      {:ok, {deleted, echoes}} ->
        Enum.each(echoes, &broadcast_echo/1)
        {:ok, deleted}

      error ->
        error
    end
  end

  def delete_thought(%Thought{}), do: {:error, :already_deleted}

  @doc """
  Deletes one Echo from its platform while its Thought stays: it's
  `deleting`, with a `Workers.DeleteEcho` job. An Echo that couldn't be
  deleted before can be tried again this way.
  """
  @spec delete_echo(Echo.t()) :: {:ok, Echo.t()} | {:error, :not_deletable}
  def delete_echo(%Echo{state: state} = echo) when state in @deletable do
    case Repo.transact(fn -> start_deleting(echo) end) do
      {:ok, echo} -> {:ok, broadcast_echo(echo)}
      error -> error
    end
  end

  def delete_echo(%Echo{}), do: {:error, :not_deletable}

  @doc """
  Whether a Thought with this number was deleted. Its page answers 410
  rather than 404.
  """
  @spec deleted?(integer()) :: boolean()
  def deleted?(number) do
    Repo.exists?(from t in Thought, where: t.number == ^number and not is_nil(t.deleted_at))
  end

  @doc """
  Queues a `Workers.DeleteMedia` job for every deleted Thought with
  files, for Thoughts deleted before their files were deleted with them.
  Returns how many jobs were queued. A key still in use is skipped, so
  running it again is safe.
  """
  @spec delete_deleted_media() :: non_neg_integer()
  def delete_deleted_media do
    jobs =
      from(t in Thought, where: not is_nil(t.deleted_at), order_by: t.id)
      |> Repo.all()
      |> Enum.map(&Workers.DeleteMedia.new_for/1)
      |> Enum.reject(&is_nil/1)

    jobs |> Oban.insert_all() |> length()
  end

  defp delete_media(thought_or_draft) do
    case Workers.DeleteMedia.new_for(thought_or_draft) do
      nil ->
        :ok

      job ->
        with {:ok, _job} <- Oban.insert(job), do: :ok
    end
  end

  defp delete_echoes(echoes) do
    Enum.reduce_while(echoes, {:ok, []}, fn echo, {:ok, deleting} ->
      case start_deleting(echo) do
        {:ok, echo} -> {:cont, {:ok, deleting ++ [echo]}}
        error -> {:halt, error}
      end
    end)
  end

  defp start_deleting(echo) do
    with {:ok, echo} <-
           echo |> Echo.changeset(%{state: :deleting, last_error: nil}) |> Repo.update(),
         {:ok, _job} <- Oban.insert(Workers.DeleteEcho.new_for(echo.id)) do
      {:ok, echo}
    end
  end

  ## Echoes in the admin

  @echoes_topic "echoes"

  @doc """
  Thoughts newest first, with all their Echoes whatever their state, for
  the admin. A deleted Thought stays until every one of its Echoes is
  `deleted`, so one that couldn't be deleted is still there to remove by
  hand.

  ## Options

    * `:limit`: at most this many
    * `:before`: only those numbered below this, for the next page
    * `:from`: only those numbered this or above
  """
  @spec list_with_echoes(keyword()) :: [Thought.t()]
  def list_with_echoes(opts \\ []) do
    query =
      in_admin()
      |> order_by(desc: :number)
      |> preload(echoes: ^order_by(Echo, :platform))

    query =
      case Keyword.fetch(opts, :before) do
        {:ok, number} -> where(query, [t], t.number < ^number)
        :error -> query
      end

    query =
      case Keyword.fetch(opts, :from) do
        {:ok, number} -> where(query, [t], t.number >= ^number)
        :error -> query
      end

    query =
      case Keyword.fetch(opts, :limit) do
        {:ok, count} -> limit(query, ^count)
        :error -> query
      end

    Repo.all(query)
  end

  @doc """
  Groups the admin's Thoughts into chains, newest chain first. Each is
  `%{id: root_id, thoughts: [oldest | follow_ups]}`, holding every Thought
  in its chain with all their Echoes, including ones not among `thoughts`.

  A deleted Thought stands alone, as it does on the site, where it breaks
  the chain it was in.
  """
  @spec admin_chains([Thought.t()]) :: [%{id: integer(), thoughts: [Thought.t()]}]
  def admin_chains(thoughts) do
    thoughts
    |> Enum.reduce({[], MapSet.new()}, fn thought, {chains, seen} ->
      if MapSet.member?(seen, thought.id) do
        {chains, seen}
      else
        chain = admin_chain(thought)
        {[chain | chains], Enum.into(Enum.map(chain.thoughts, & &1.id), seen)}
      end
    end)
    |> elem(0)
    |> Enum.uniq_by(& &1.id)
    |> Enum.sort_by(&List.last(&1.thoughts).number, :desc)
  end

  @doc "The admin's chain a Thought belongs to: see `admin_chains/1`."
  @spec admin_chain(Thought.t()) :: %{id: integer(), thoughts: [Thought.t()]}
  def admin_chain(%Thought{deleted_at: nil} = thought) do
    thoughts =
      thought
      |> chain()
      |> Repo.preload([echoes: order_by(Echo, :platform)], force: true)

    %{id: hd(thoughts).id, thoughts: thoughts}
  end

  def admin_chain(thought) do
    %{id: thought.id, thoughts: [Repo.preload(thought, echoes: order_by(Echo, :platform))]}
  end

  @doc "A Thought, deleted or not, with all its Echoes, or nil."
  @spec get_with_echoes(integer()) :: Thought.t() | nil
  def get_with_echoes(id) do
    Thought |> Repo.get(id) |> Repo.preload(echoes: order_by(Echo, :platform))
  end

  @doc """
  Whether the admin still lists this Thought, with its Echoes preloaded:
  see `list_with_echoes/1`.
  """
  @spec in_admin?(Thought.t()) :: boolean()
  def in_admin?(%Thought{deleted_at: nil}), do: true
  def in_admin?(%Thought{echoes: echoes}), do: Enum.any?(echoes, &(&1.state != :deleted))

  @doc "Finds an Echo by id. Raises if there's none."
  @spec get_echo!(integer()) :: Echo.t()
  def get_echo!(id), do: Repo.get!(Echo, id)

  @doc """
  Subscribes the caller to Echo changes. Each one arrives as
  `{:echo_changed, echo}`.
  """
  @spec subscribe_echoes() :: :ok | {:error, term()}
  def subscribe_echoes, do: Phoenix.PubSub.subscribe(BrilliantFantastic.PubSub, @echoes_topic)

  @doc "Tells subscribers an Echo changed, and returns it."
  @spec broadcast_echo(Echo.t()) :: Echo.t()
  def broadcast_echo(%Echo{} = echo) do
    Phoenix.PubSub.broadcast(BrilliantFantastic.PubSub, @echoes_topic, {:echo_changed, echo})
    echo
  end

  @doc """
  Sends a `failed` Echo again: it's `pending` with a new job. Its saved
  `parts` stay, so a Bluesky thread that may have gone out is checked for
  before it's sent again.
  """
  @spec retry_echo(Echo.t()) :: {:ok, Echo.t()} | {:error, :not_failed}
  def retry_echo(%Echo{state: :failed} = echo), do: requeue(echo, %{})
  def retry_echo(%Echo{}), do: {:error, :not_failed}

  @doc """
  Sends an `uncertain` Echo again, once an admin has checked it didn't post:
  it's `pending` with a new job. Its saved `parts` are cleared, since the
  publisher takes them as a sign of an attempt that stopped mid-send and
  wouldn't send.
  """
  @spec send_echo_again(Echo.t()) :: {:ok, Echo.t()} | {:error, :not_uncertain}
  def send_echo_again(%Echo{state: :uncertain} = echo), do: requeue(echo, %{parts: []})
  def send_echo_again(%Echo{}), do: {:error, :not_uncertain}

  @doc """
  Marks an `uncertain` Echo `published` at the address an admin found it at.
  See `Echo.posted_changeset/2`.
  """
  @spec mark_echo_posted(Echo.t(), map()) ::
          {:ok, Echo.t()} | {:error, Ecto.Changeset.t()} | {:error, :not_uncertain}
  def mark_echo_posted(%Echo{state: :uncertain} = echo, attrs) do
    with {:ok, echo} <- echo |> Echo.posted_changeset(attrs) |> Repo.update() do
      {:ok, broadcast_echo(echo)}
    end
  end

  def mark_echo_posted(%Echo{}, _attrs), do: {:error, :not_uncertain}

  @doc "A form's changeset for `mark_echo_posted/2`."
  @spec change_echo_posted(Echo.t(), map()) :: Ecto.Changeset.t()
  def change_echo_posted(%Echo{} = echo, attrs \\ %{}), do: Echo.posted_changeset(echo, attrs)

  # The job that sent it before was cancelled or discarded, so its
  # uniqueness doesn't stand in the way of a new one.
  defp requeue(echo, attrs) do
    attrs = Map.merge(attrs, %{state: :pending, last_error: nil})

    Repo.transact(fn ->
      with {:ok, echo} <- echo |> Echo.changeset(attrs) |> Repo.update(),
           {:ok, _job} <- Oban.insert(Workers.Echo.new_for(echo.id)) do
        {:ok, echo}
      end
    end)
    |> case do
      {:ok, echo} -> {:ok, broadcast_echo(echo)}
      error -> error
    end
  end

  defp validate_something_to_say(changeset) do
    body = Ecto.Changeset.get_field(changeset, :body) || ""

    if String.trim(body) == "",
      do: Ecto.Changeset.add_error(changeset, :body, "can't be blank"),
      else: changeset
  end

  defp create_echoes(thought, platforms) do
    Enum.reduce_while(platforms, {:ok, []}, fn platform, {:ok, echoes} ->
      with {:ok, echo} <-
             %Echo{thought_id: thought.id}
             |> Echo.changeset(%{platform: platform, state: :pending})
             |> Repo.insert(),
           {:ok, _job} <- Oban.insert(Workers.Echo.new_for(echo.id)) do
        {:cont, {:ok, echoes ++ [echo]}}
      else
        error -> {:halt, error}
      end
    end)
  end

  defp not_deleted, do: where(Thought, [t], is_nil(t.deleted_at))

  defp in_admin do
    echoes_left =
      Echo
      |> where([e], e.thought_id == parent_as(:thought).id)
      |> where([e], e.state != :deleted)

    from(t in Thought, as: :thought)
    |> where([t], is_nil(t.deleted_at) or exists(subquery(echoes_left)))
  end

  defp preloads do
    [
      echoes: where(Echo, state: :published),
      follows: not_deleted()
    ]
  end

  defp root(%Thought{follows_id: nil} = thought), do: thought

  defp root(thought) do
    case Repo.get(not_deleted(), thought.follows_id) do
      nil -> thought
      parent -> parent |> Repo.preload(preloads()) |> root()
    end
  end

  defp follow_ups(thought) do
    case follow_up(thought) do
      nil -> []
      next -> [next | follow_ups(next)]
    end
  end

  defp root_id(thought, by_id) do
    case by_id[thought.follows_id] do
      nil -> thought.id
      parent -> root_id(parent, by_id)
    end
  end
end
