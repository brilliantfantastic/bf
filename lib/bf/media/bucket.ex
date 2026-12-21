defmodule BrilliantFantastic.Media.Bucket do
  @moduledoc """
  The media bucket, through the S3 API that Tigris speaks. Req signs each
  request (AWS Signature Version 4), so no SDK is needed.

  Every function takes the bucket's connection as options:

    * `:bucket` and `:endpoint`, from `config :bf, :media_bucket` and
      `:media_endpoint`
    * `:access_key_id` and `:secret_access_key`

  Files are stored at their media key, as served by `BrilliantFantastic.Media`.
  """

  # Media keys never change once uploaded, so browsers and caches keep them.
  @cache_control "public, max-age=31536000, immutable"

  @doc "Uploads a file's contents to a key, with the given content type."
  @spec put(String.t(), iodata(), String.t(), keyword()) :: :ok | {:error, term()}
  def put(key, body, content_type, opts) do
    case Req.put(req(opts),
           url: path(key, opts),
           body: body,
           headers: [content_type: content_type, cache_control: @cache_control]
         ) do
      {:ok, %{status: status}} when status in 200..299 -> :ok
      {:ok, response} -> {:error, {:http, response.status, response.body}}
      {:error, exception} -> {:error, exception}
    end
  end

  @doc "Whether a key is already in the bucket."
  @spec exists?(String.t(), keyword()) :: {:ok, boolean()} | {:error, term()}
  def exists?(key, opts) do
    case Req.head(req(opts), url: path(key, opts)) do
      {:ok, %{status: 200}} -> {:ok, true}
      {:ok, %{status: 404}} -> {:ok, false}
      {:ok, response} -> {:error, {:http, response.status, response.body}}
      {:error, exception} -> {:error, exception}
    end
  end

  defp path(key, opts), do: "/#{Keyword.fetch!(opts, :bucket)}/#{key}"

  defp req(opts) do
    Req.new(
      base_url: Keyword.fetch!(opts, :endpoint),
      aws_sigv4: [
        access_key_id: Keyword.fetch!(opts, :access_key_id),
        secret_access_key: Keyword.fetch!(opts, :secret_access_key),
        service: :s3,
        region: "auto"
      ],
      retry: :transient
    )
    |> Req.merge(Application.get_env(:bf, :media_req_options, []))
  end
end
