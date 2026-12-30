defmodule BrilliantFantastic.Media.Bucket do
  @moduledoc """
  The media bucket: putting files at their media key, checking whether a
  key is there, and deleting it. Files are stored at the key `BrilliantFantastic.Media`
  serves them at. Talks to Tigris through `BrilliantFantastic.Media.Tigris`,
  and takes the same connection options.
  """

  alias BrilliantFantastic.Media.Tigris

  # Media keys never change once uploaded, so browsers and caches keep them.
  @cache_control "public, max-age=31536000, immutable"

  @doc "Uploads a file's contents to a key, with the given content type."
  @spec put(String.t(), iodata(), String.t(), keyword()) :: :ok | {:error, term()}
  def put(key, body, content_type, opts) do
    headers = [content_type: content_type, cache_control: @cache_control]

    case Tigris.put_object(key, body, headers, opts) do
      {:ok, %{status: status}} when status in 200..299 -> :ok
      {:ok, response} -> {:error, {:http, response.status, response.body}}
      {:error, exception} -> {:error, exception}
    end
  end

  @doc "Whether a key is already in the bucket."
  @spec exists?(String.t(), keyword()) :: {:ok, boolean()} | {:error, term()}
  def exists?(key, opts) do
    case Tigris.head_object(key, opts) do
      {:ok, %{status: 200}} -> {:ok, true}
      {:ok, %{status: 404}} -> {:ok, false}
      {:ok, response} -> {:error, {:http, response.status, response.body}}
      {:error, exception} -> {:error, exception}
    end
  end

  @doc "Deletes a key. A key that isn't there is already deleted, so that's `:ok` too."
  @spec delete(String.t(), keyword()) :: :ok | {:error, term()}
  def delete(key, opts) do
    case Tigris.delete_object(key, opts) do
      {:ok, %{status: status}} when status in 200..299 or status == 404 -> :ok
      {:ok, response} -> {:error, {:http, response.status, response.body}}
      {:error, exception} -> {:error, exception}
    end
  end
end
