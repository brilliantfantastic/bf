defmodule BrilliantFantastic.Thoughts.Workers.DeleteEcho do
  @moduledoc """
  Deletes an Echo from its platform. One job per Echo, queued when an admin
  deletes its Thought or just the Echo (see
  `BrilliantFantastic.Thoughts.delete_thought/1` and `delete_echo/1`).

  The platform's `BrilliantFantastic.Thoughts.Publisher` does the deleting;
  this job keeps the Echo's state. The Echo is `deleting` until it's gone,
  then `deleted`. It's `delete_failed`, for an admin to remove by hand, after
  the last of 5 attempts, or at once when the connection has to be made
  again or the platform refuses. Every change is broadcast, like the
  sending job's.

  It runs in the `echoes` queue with the sending job, one at a time, so it
  never deletes an Echo while it's being sent. Whatever state that leaves
  the Echo in, this job still deletes it.

  A platform with no publisher configured snoozes, as sending does.
  """
  use Oban.Worker,
    queue: :echoes,
    max_attempts: 5,
    unique: [keys: [:echo_id], period: :infinity]

  alias BrilliantFantastic.{Repo, Thoughts}
  alias BrilliantFantastic.Thoughts.{Echo, Publisher}

  @doc "A job to delete the Echo with this id."
  def new_for(echo_id), do: new(%{echo_id: echo_id})

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"echo_id" => echo_id}} = job) do
    case Repo.get(Echo, echo_id) do
      nil ->
        :ok

      %Echo{state: :deleted} ->
        :ok

      echo ->
        case Publisher.for_platform(echo.platform) do
          nil -> {:snooze, 3600}
          publisher -> delete_with(publisher, update!(echo, %{state: :deleting}), job)
        end
    end
  end

  defp delete_with(publisher, echo, job) do
    case publisher.delete(echo) do
      :ok ->
        update!(echo, %{state: :deleted, last_error: nil})
        :ok

      {:error, :reconnect_needed} ->
        update!(echo, %{state: :delete_failed, last_error: "reconnect needed"})
        {:cancel, :reconnect_needed}

      {:error, {:refused, message}} ->
        update!(echo, %{state: :delete_failed, last_error: message})
        {:cancel, message}

      {:error, message} ->
        state = if job.attempt >= job.max_attempts, do: :delete_failed, else: :deleting
        update!(echo, %{state: state, last_error: message})
        {:error, message}
    end
  end

  defp update!(echo, attrs) do
    echo |> Echo.changeset(attrs) |> Repo.update!() |> Thoughts.broadcast_echo()
  end
end
