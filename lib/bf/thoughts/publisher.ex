defmodule BrilliantFantastic.Thoughts.Publisher do
  @moduledoc """
  Sends an Echo to its platform, and deletes it from there.
  `BrilliantFantastic.Thoughts.Workers.Echo` and `Workers.DeleteEcho` call
  one per platform, as `config :bf, :publishers` names them, and keep the
  Echo's state.

  `publish/1` returns:

    * `{:ok, attrs}`: it's on the platform; `attrs` are the Echo's `:url`,
      `:platform_id` and `:response`
    * `{:error, :reconnect_needed}`: the connection has to be made again
      by an admin; not retried
    * `{:error, {:refused, message}}`: the platform turned it down;
      sending it again won't help, so it isn't retried
    * `{:error, {:uncertain, message}}`: it may or may not be on the
      platform, and there's no way to check; an admin decides
    * `{:error, message}`: it failed and is worth trying again

  `delete/1` returns `:ok` once nothing of the Echo is left on the
  platform, including when nothing was ever sent. Its errors are
  `:reconnect_needed`, `{:refused, message}` (it can't be deleted from
  here, so an admin removes it by hand) and `message` (worth trying
  again).
  """

  alias BrilliantFantastic.Thoughts.Echo

  @type result ::
          {:ok, map()}
          | {:error,
             :reconnect_needed | {:refused, String.t()} | {:uncertain, String.t()} | String.t()}

  @doc "Sends the Echo, with its Thought preloaded."
  @callback publish(Echo.t()) :: result()

  @type delete_result ::
          :ok | {:error, :reconnect_needed | {:refused, String.t()} | String.t()}

  @doc "Deletes the Echo from its platform."
  @callback delete(Echo.t()) :: delete_result()

  @doc "The configured publishers, by platform."
  @spec publishers() :: %{String.t() => module()}
  def publishers, do: Application.get_env(:bf, :publishers, %{})

  @doc "The publisher for a platform, or `nil` if it can't be sent yet."
  @spec for_platform(String.t()) :: module() | nil
  def for_platform(platform), do: publishers()[platform]
end
