defmodule BrilliantFantastic.Thoughts.Workers.ImportBlueskyPosts do
  @moduledoc """
  Every 5 minutes (see the cron in `config :bf, Oban`), imports the posts
  an admin wrote on Bluesky first, so they come in as Thoughts without
  being asked (see `Thoughts.import_post/2`).

  It reads the connected account's newest posts from Bluesky's public
  AppView (`app.bsky.feed.getAuthorFeed`), the same place the import reads
  a post from, and imports each, oldest first, unless it's:

    * a repost, or another account's post
    * on the site already: the first post or any part of a Bluesky Echo
      in any state. The site's own Echoes are saved with their posts'
      addresses before they're sent, so they never come back, and a post
      whose Thought was deleted never returns.
    * a reply to someone else, or a reply within a thread that isn't on
      the site (the import brings a thread in with its first post)
    * less than 3 minutes old, so a thread being written has time to
      finish. A reply added after its thread came in becomes a follow-up.
    * more than a day old. That keeps the first run from importing the
      account's history, and stops a post that can't be imported from
      being tried forever. An admin can still import one by hand.

  A post that fails to import, say because a photo couldn't be copied, is
  logged with its address and tried again next time; the others still
  come in. The job fails only when the posts can't be read. Without a
  Bluesky connection it does nothing.

  It runs in its own queue, one job at a time, so two runs never import
  the same post.
  """
  use Oban.Worker, queue: :imports, max_attempts: 1

  import Ecto.Query

  require Logger

  alias BrilliantFantastic.{Connections, Repo, Thoughts}
  alias BrilliantFantastic.Connections.{AtProto, Connection}
  alias BrilliantFantastic.Thoughts.Echo
  alias BrilliantFantastic.Thoughts.Import.Bluesky.Post

  # How many of the newest posts to look at each run.
  @limit 50
  # A post this new may be the start of a thread still being written.
  @min_age_seconds 3 * 60
  # A post older than this is left alone.
  @max_age_seconds 24 * 60 * 60

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    case Connections.get_connection(:bluesky) do
      %Connection{account_id: "did:" <> _ = did} -> import_new(did, DateTime.utc_now())
      _not_connected -> :ok
    end
  end

  defp import_new(did, now) do
    appview = Application.get_env(:bf, :bluesky, [])[:appview]

    case AtProto.get_author_feed(appview, did, @limit) do
      {:ok, feed} ->
        posts = feed |> Enum.filter(&own_post?(&1, did)) |> Enum.map(& &1["post"])
        on_site = posts |> Enum.flat_map(&[&1["uri"], parent(&1)]) |> on_site()

        _on_site =
          posts
          |> Enum.sort_by(&created_at_unix/1)
          |> Enum.reduce(on_site, &import_post(&1, &2, did, now))

        :ok

      {:error, reason} ->
        {:error, "Couldn't read the Bluesky account's posts: #{inspect(reason)}"}
    end
  end

  defp own_post?(%{"post" => %{"uri" => uri, "author" => %{"did" => did}}} = item, did)
       when is_binary(uri),
       do: is_nil(item["reason"])

  defp own_post?(_item, _did), do: false

  # `on_site` is the addresses of posts the site has, and grows with each
  # import: a thread's replies come in with its first post.
  defp import_post(post, on_site, did, now) do
    case skip(post, on_site, did, now) do
      nil ->
        case Thoughts.import_post(:bluesky, post["uri"]) do
          {:ok, thought} ->
            [echo] = thought.echoes
            Thoughts.broadcast_echo(echo)
            Logger.info("Imported #{Post.url(post)} as Thought ##{thought.number}")
            Enum.reduce(echo.parts, on_site, &MapSet.put(&2, &1.uri))

          {:error, message} ->
            Logger.warning("Couldn't import the Bluesky post #{Post.url(post)}: #{message}")
            on_site
        end

      reason ->
        Logger.debug("Not importing the Bluesky post #{Post.url(post)}: #{reason}")
        on_site
    end
  end

  defp skip(post, on_site, did, now) do
    age = DateTime.diff(now, Post.created_at(post) || now)
    parent = parent(post)

    cond do
      MapSet.member?(on_site, post["uri"]) -> "it's on the site"
      age < @min_age_seconds -> "it's too new"
      age > @max_age_seconds -> "it's too old"
      is_nil(parent) -> nil
      author(parent) != did -> "it replies to someone else"
      not MapSet.member?(on_site, parent) -> "its thread isn't on the site"
      true -> nil
    end
  end

  defp parent(post), do: get_in(post, ["record", "reply", "parent", "uri"])

  # Every post address held by a Bluesky Echo with any of these posts, in
  # any state.
  defp on_site(uris) do
    uris = Enum.filter(uris, &is_binary/1)

    from(e in Echo,
      where: e.platform == "bluesky",
      where:
        e.platform_id in ^uris or
          fragment(
            "EXISTS (SELECT 1 FROM jsonb_array_elements(?) AS p WHERE p->>'uri' = ANY(?))",
            e.parts,
            ^uris
          )
    )
    |> Repo.all()
    |> Enum.flat_map(fn echo -> [echo.platform_id | Enum.map(echo.parts, & &1.uri)] end)
    |> MapSet.new()
  end

  defp author("at://" <> rest), do: rest |> String.split("/") |> hd()
  defp author(_uri), do: nil

  defp created_at_unix(post) do
    case Post.created_at(post) do
      nil -> 0
      time -> DateTime.to_unix(time)
    end
  end
end
