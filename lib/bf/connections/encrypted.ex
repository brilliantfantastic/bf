defmodule BrilliantFantastic.Connections.Encrypted do
  @moduledoc """
  An Ecto type that keeps a map encrypted at rest, with `Plug.Crypto` and a
  key derived from the endpoint's `secret_key_base`.

  A value that no longer decrypts, such as after `secret_key_base` changes,
  loads as `nil`, so the connection reads as needing a reconnect instead of
  crashing the query.
  """
  use Ecto.Type

  @salt "connection credentials"

  @impl true
  def type, do: :string

  @impl true
  def cast(value) when is_map(value), do: {:ok, value}
  def cast(_value), do: :error

  @impl true
  def dump(value) when is_map(value), do: {:ok, Plug.Crypto.encrypt(secret(), @salt, value)}
  def dump(_value), do: :error

  @impl true
  def load(token) when is_binary(token) do
    case Plug.Crypto.decrypt(secret(), @salt, token, max_age: :infinity) do
      {:ok, value} when is_map(value) -> {:ok, value}
      _ -> {:ok, nil}
    end
  end

  defp secret do
    :bf
    |> Application.fetch_env!(BrilliantFantasticWeb.Endpoint)
    |> Keyword.fetch!(:secret_key_base)
  end
end
