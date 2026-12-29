defmodule BrilliantFantastic.Thoughts.Workers.ConnectionCheck do
  @moduledoc """
  Once a day (see the cron in `config :bf, Oban`):

    * Looks up each published Bluesky Echo from the last 30 days by its
      first post's key, and marks the ones that are gone `removed`.
      Neither platform tells the site when a post is deleted there. Older
      Echoes aren't checked, so the check doesn't grow with every Thought.
    * Emails the admins from 7 days before the LinkedIn token expires, and
      whenever Bluesky can't be signed in to (see
      `BrilliantFantastic.Connections.Notifier`). It emails every day until
      the connection is fixed.

  LinkedIn Echoes aren't checked: reading posts back needs the restricted
  `r_member_social` permission.

  It runs in the `echoes` queue, one job at a time with sending and
  deleting, so it never checks an Echo while it's being changed.
  """
  use Oban.Worker, queue: :echoes, max_attempts: 3

  import Ecto.Query

  require Logger

  alias BrilliantFantastic.{Connections, Repo, Thoughts}
  alias BrilliantFantastic.Connections.{AtProto, Connection, Notifier}
  alias BrilliantFantastic.Thoughts.Echo

  # Email from this many days before LinkedIn's token expires.
  @warn_days 7

  # Check Bluesky Echoes made in this many days.
  @lookback_days 30

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    now = DateTime.utc_now()

    check_bluesky_echoes(now)
    check_linkedin(now)
    check_bluesky_session(now)
    :ok
  end

  defp check_bluesky_echoes(now) do
    service = bluesky_service()
    since = DateTime.add(now, -@lookback_days, :day)

    Echo
    |> where(platform: "bluesky", state: :published)
    |> where([e], e.inserted_at >= ^since)
    |> Repo.all()
    |> Enum.each(&check_echo(&1, service))
  end

  defp check_echo(echo, service) do
    with "at://" <> path <- echo.platform_id || "",
         [repo, collection, rkey] <- String.split(path, "/"),
         {:error, :not_found} <- AtProto.get_record(service, repo, collection, rkey) do
      echo |> Echo.changeset(%{state: :removed}) |> Repo.update!() |> Thoughts.broadcast_echo()
    else
      {:ok, _record} ->
        :ok

      {:error, reason} ->
        Logger.warning("Couldn't check Bluesky Echo #{echo.id}: #{inspect(reason)}")

      _unreadable ->
        Logger.warning(
          "Bluesky Echo #{echo.id} has no post to check: #{inspect(echo.platform_id)}"
        )
    end
  end

  # The account's own PDS when there's a connection, else the configured
  # one. Reading a record needs no sign-in.
  defp bluesky_service do
    case Connections.get_connection(:bluesky) do
      %Connection{credentials: %{"service" => service}} -> service
      _none -> Application.get_env(:bf, :bluesky, [])[:service]
    end
  end

  # Only once it has been connected: there's nothing to warn about before.
  defp check_linkedin(now) do
    with %Connection{} = connection <- Connections.get_connection(:linkedin) do
      days = Connections.days_until_expiry(connection, now)

      cond do
        Connections.reconnect_needed?(connection, now) -> Notifier.deliver_linkedin_expired()
        days && days <= @warn_days -> Notifier.deliver_linkedin_expiring(days)
        true -> :ok
      end
    end
  end

  # Only once Bluesky is set up: with no app password and no connection,
  # it was never meant to work.
  defp check_bluesky_session(now) do
    if Connections.configured?(:bluesky) or Connections.get_connection(:bluesky) do
      case Connections.bluesky_session(now) do
        {:ok, _connection} ->
          :ok

        {:error, :reconnect_needed} ->
          Notifier.deliver_bluesky_broken()

        # Bluesky was unreachable or erred: not a sign the connection is
        # broken, so tomorrow's check tries again.
        {:error, reason} ->
          Logger.warning("Couldn't check the Bluesky session: #{inspect(reason)}")
      end
    end
  end
end
