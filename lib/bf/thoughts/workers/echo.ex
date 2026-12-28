defmodule BrilliantFantastic.Thoughts.Workers.Echo do
  @moduledoc """
  Sends a `pending` Echo to its platform. One job per Echo, queued with it
  when an admin confirms a Thought (see `BrilliantFantastic.Thoughts.publish/2`).

  Sending isn't built yet: Bluesky comes in BF-211 and LinkedIn in BF-212.
  Until then the job snoozes, so the Echoes queued meanwhile wait for the
  code that sends them instead of failing.
  """
  use Oban.Worker,
    queue: :echoes,
    max_attempts: 5,
    unique: [keys: [:echo_id], period: :infinity]

  @doc "A job to send the Echo with this id."
  def new_for(echo_id), do: new(%{echo_id: echo_id})

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"echo_id" => _echo_id}}), do: {:snooze, 3600}
end
