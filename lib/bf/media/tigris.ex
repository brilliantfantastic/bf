defmodule BrilliantFantastic.Media.Tigris do
  @moduledoc """
  Tigris's S3 API, over Req. Req signs each request (AWS Signature Version
  4), so no SDK is needed.

  Every function takes the connection as options:

    * `:bucket` and `:endpoint`, from `config :bf, :media_bucket` and
      `:media_endpoint`
    * `:access_key_id` and `:secret_access_key`, the Tigris access key
  """

  @doc "Puts an object at a key, with the given headers."
  @spec put_object(String.t(), iodata(), keyword(), keyword()) ::
          {:ok, Req.Response.t()} | {:error, Exception.t()}
  def put_object(key, body, headers, opts) do
    Req.put(req(opts), url: path(key, opts), body: body, headers: headers)
  end

  @doc "Looks up an object's headers, without its body."
  @spec head_object(String.t(), keyword()) :: {:ok, Req.Response.t()} | {:error, Exception.t()}
  def head_object(key, opts) do
    Req.head(req(opts), url: path(key, opts))
  end

  @doc "Deletes the object at a key."
  @spec delete_object(String.t(), keyword()) :: {:ok, Req.Response.t()} | {:error, Exception.t()}
  def delete_object(key, opts) do
    Req.delete(req(opts), url: path(key, opts))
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
    |> Req.merge(Application.get_env(:bf, :tigris_req_options, []))
  end
end
