defmodule BrilliantFantastic.Thoughts do
  @moduledoc """
  Thoughts: short messages by Jamie whose copy of record lives on the site.

  They're stored in Postgres. They launch with a backfill of Jamie's Bluesky
  posts (`BrilliantFantastic.Thoughts.Backfill`), which `import_backfill/0`
  loads. The pages are only routed where `config :bf, :thoughts_enabled` is
  true.
  """
  import Ecto.Query

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts.{Backfill, Thought}

  @preloads [:echoes, :follows]

  @doc "Whether the Thoughts pages are on. Off in production until launch."
  @spec enabled?() :: boolean()
  def enabled?, do: Application.get_env(:bf, :thoughts_enabled, false)

  @doc "All Thoughts, newest first."
  @spec list() :: [Thought.t()]
  def list do
    Thought |> order_by(desc: :number) |> preload(^@preloads) |> Repo.all()
  end

  @doc "The newest `count` Thoughts."
  @spec recent(non_neg_integer()) :: [Thought.t()]
  def recent(count) do
    Thought |> order_by(desc: :number) |> limit(^count) |> preload(^@preloads) |> Repo.all()
  end

  @doc "Finds a Thought by its number, or returns nil."
  @spec get_by_number(integer()) :: Thought.t() | nil
  def get_by_number(number) do
    Thought |> Repo.get_by(number: number) |> Repo.preload(@preloads)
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
    Thought
    |> where(follows_id: ^thought.id)
    |> order_by(:number)
    |> limit(1)
    |> preload(^@preloads)
    |> Repo.one()
  end

  @doc "The Thought published just after this one, if any."
  @spec newer(Thought.t()) :: Thought.t() | nil
  def newer(thought) do
    Thought
    |> where([t], t.number > ^thought.number)
    |> order_by(:number)
    |> limit(1)
    |> Repo.one()
  end

  @doc "The Thought published just before this one, if any."
  @spec older(Thought.t()) :: Thought.t() | nil
  def older(thought) do
    Thought
    |> where([t], t.number < ^thought.number)
    |> order_by(desc: :number)
    |> limit(1)
    |> Repo.one()
  end

  @doc """
  Loads the Bluesky backfill into the database. Safe to run again: each
  Thought is matched by number and updated, and its Echoes replaced.
  """
  @spec import_backfill([map()]) :: {:ok, non_neg_integer()} | {:error, term()}
  def import_backfill(entries \\ Backfill.all()) do
    Repo.transaction(fn ->
      ids = Map.new(entries, &{&1.number, import_thought(&1).id})
      Enum.each(entries, &link_follow_up(&1, ids))
      length(entries)
    end)
  end

  # Inserts or updates one backfilled Thought, matched by number. Follow-ups
  # are linked afterwards, once every Thought has an id.
  defp import_thought(attrs) do
    (Repo.get_by(Thought, number: attrs.number) || %Thought{})
    |> Repo.preload(:echoes)
    |> Thought.backfill_changeset(Map.delete(attrs, :follows))
    |> Repo.insert_or_update()
    |> case do
      {:ok, thought} -> thought
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  defp link_follow_up(%{number: number} = attrs, ids) do
    follows_id = if attrs[:follows], do: Map.fetch!(ids, attrs.follows)
    Thought |> where(number: ^number) |> Repo.update_all(set: [follows_id: follows_id])
  end

  defp root(%Thought{follows_id: nil} = thought), do: thought

  defp root(thought) do
    case Repo.get(Thought, thought.follows_id) do
      nil -> thought
      parent -> parent |> Repo.preload(@preloads) |> root()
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
