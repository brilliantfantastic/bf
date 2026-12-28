defmodule BrilliantFantastic.Media do
  @moduledoc """
  Where Thoughts' photos and videos are served from.

  Media is stored by key, such as `thoughts/62-1.webp`, and `url/1` joins
  the key to `config :bf, :media_url`: the public Tigris bucket at
  `https://media.bf.lol`. `BrilliantFantastic.Media.Bucket`
  puts files there.
  """

  @doc "The public address of a media key, or nil for no key."
  @spec url(String.t() | nil) :: String.t() | nil
  def url(nil), do: nil
  def url(key), do: base_url() <> "/" <> key

  @doc """
  The options `BrilliantFantastic.Media.Bucket` needs to upload: the
  bucket and endpoint from config, and the Tigris access key from
  `config :bf, :media_credentials` (secrets, set in `config/runtime.exs`).
  `{:error, :not_configured}` when the key isn't set.
  """
  @spec bucket_options() :: {:ok, keyword()} | {:error, :not_configured}
  def bucket_options do
    credentials = Application.get_env(:bf, :media_credentials, [])

    if present?(credentials[:access_key_id]) and present?(credentials[:secret_access_key]) do
      {:ok,
       [
         bucket: Application.fetch_env!(:bf, :media_bucket),
         endpoint: Application.fetch_env!(:bf, :media_endpoint),
         access_key_id: credentials[:access_key_id],
         secret_access_key: credentials[:secret_access_key]
       ]}
    else
      {:error, :not_configured}
    end
  end

  @doc "Downloads a media file's bytes from its public address."
  @spec read(String.t()) :: {:ok, binary()} | {:error, term()}
  def read(key) do
    case Req.new(url: url(key), retry: :transient, decode_body: false)
         |> Req.merge(Application.get_env(:bf, :media_req_options, []))
         |> Req.get() do
      {:ok, %Req.Response{status: 200, body: bytes}} -> {:ok, bytes}
      {:ok, %Req.Response{status: status}} -> {:error, {:http, status}}
      {:error, exception} -> {:error, exception}
    end
  end

  defp present?(value), do: is_binary(value) and value != ""

  defp base_url, do: Application.fetch_env!(:bf, :media_url)
end
