defmodule BrilliantFantastic.Thoughts.Workers.Echo do
  @moduledoc """
  Sends an Echo to its platform. One job per Echo, queued with it when an
  admin confirms a Thought (see `BrilliantFantastic.Thoughts.publish/2`).

  The platform's `BrilliantFantastic.Thoughts.Publisher` does the sending;
  this job keeps the Echo's state. The Echo is `sending` while an attempt
  runs, back to `pending` with its `last_error` while it waits to be tried
  again, `published` once it's out, and `failed` after the last of 5
  attempts. Expired credentials ("reconnect needed") and a refusal fail it
  at once, since trying again won't help. An Echo that may or may not have
  posted, with no way to check, is `uncertain` and waits for an admin.
  Every change is broadcast (see `BrilliantFantastic.Thoughts.subscribe_echoes/0`),
  so the admin's list of Thoughts keeps up.

  A platform with no publisher configured snoozes, so its Echoes wait for
  one instead of failing.
  """
  use Oban.Worker,
    queue: :echoes,
    max_attempts: 5,
    unique: [keys: [:echo_id], period: :infinity]

  alias BrilliantFantastic.{Repo, Thoughts}
  alias BrilliantFantastic.Thoughts.{Echo, Publisher}

  @sendable [:pending, :sending, :failed]

  @doc "A job to send the Echo with this id."
  def new_for(echo_id), do: new(%{echo_id: echo_id})

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"echo_id" => echo_id}} = job) do
    case Repo.get(Echo, echo_id) do
      %Echo{state: state} = echo when state in @sendable ->
        case Publisher.for_platform(echo.platform) do
          nil ->
            {:snooze, 3600}

          publisher ->
            echo =
              echo
              |> update!(%{state: :sending, attempts: echo.attempts + 1})
              |> Repo.preload(:thought)

            send_with(publisher, echo, job: job)
        end

      # Gone, or already sent or deleted: nothing to do.
      _other ->
        :ok
    end
  end

  defp send_with(publisher, echo, job: job) do
    case publisher.publish(echo) do
      {:ok, attrs} ->
        update!(echo, Map.merge(attrs, %{state: :published, last_error: nil}))
        :ok

      {:error, :reconnect_needed} ->
        update!(echo, %{state: :failed, last_error: "reconnect needed"})
        {:cancel, :reconnect_needed}

      {:error, {:refused, message}} ->
        update!(echo, %{state: :failed, last_error: message})
        {:cancel, message}

      {:error, {:uncertain, message}} ->
        update!(echo, %{state: :uncertain, last_error: message})
        {:cancel, message}

      {:error, message} ->
        state = if job.attempt >= job.max_attempts, do: :failed, else: :pending
        update!(echo, %{state: state, last_error: message})
        {:error, message}
    end
  end

  defp update!(echo, attrs) do
    echo |> Echo.changeset(attrs) |> Repo.update!() |> Thoughts.broadcast_echo()
  end
end
