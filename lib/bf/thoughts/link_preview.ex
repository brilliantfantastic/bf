defmodule BrilliantFantastic.Thoughts.LinkPreview do
  @moduledoc """
  Makes a Thought's link card from the linked page's Open Graph tags.

  `fetch/1` reads the page with Req, and `Parser` reads the card's details
  from it. `copy_image/1` copies the card's image to the media bucket, so
  the card doesn't change or break when the linked site does. The copy is resized to at most 1200 pixels wide, saved
  as WebP, and stored under a key made from its contents, so copying the
  same image twice stores it once.
  """
  require Logger

  alias BrilliantFantastic.Media
  alias BrilliantFantastic.Media.Bucket
  alias BrilliantFantastic.Thoughts.LinkPreview.Parser

  @image_width 1200

  @doc """
  Reads a page with Req and parses its preview (see `Parser`). Returns
  `{:error, :no_preview}` when the page has no title to show.
  """
  @spec fetch(String.t()) :: {:ok, Parser.preview()} | {:error, term()}
  def fetch(url) do
    with :ok <- web_address(url),
         {:ok, %Req.Response{status: 200} = response} <- Req.get(req(), url: url),
         true <- html?(response) || {:error, :not_html} do
      case Parser.parse(response.body, url) do
        %{title: ""} -> {:error, :no_preview}
        preview -> {:ok, preview}
      end
    else
      {:ok, %Req.Response{status: status}} -> {:error, {:http, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Copies an image to the media bucket and returns its media key.
  """
  @spec copy_image(String.t()) :: {:ok, String.t()} | {:error, term()}
  def copy_image(image_url) do
    with :ok <- web_address(image_url),
         {:ok, bucket} <- Media.bucket_options(),
         {:ok, %Req.Response{status: 200, body: bytes}} <- Req.get(req(), url: image_url),
         {:ok, image} <- Image.from_binary(bytes),
         {:ok, image} <- Image.thumbnail(image, @image_width, resize: :down),
         {:ok, webp} <- Image.write(image, :memory, suffix: ".webp", quality: 80),
         key = "thoughts/cards/#{digest(webp)}.webp",
         :ok <- Bucket.put(key, webp, "image/webp", bucket) do
      {:ok, key}
    else
      {:ok, %Req.Response{status: status}} -> {:error, {:http, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Fetches a link's preview and copies its image, as a map of `LinkCard`
  attributes plus `image_url`, the image's original address. When the
  image can't be copied, the card goes without one.
  """
  @spec card(String.t()) :: {:ok, map()} | {:error, term()}
  def card(url) do
    with {:ok, preview} <- fetch(url) do
      {:ok, Map.put(preview, :image_key, image_key(preview.image_url))}
    end
  end

  defp image_key(nil), do: nil

  defp image_key(image_url) do
    case copy_image(image_url) do
      {:ok, key} ->
        key

      {:error, reason} ->
        Logger.warning("Couldn't copy the link card image #{image_url}: #{inspect(reason)}")
        nil
    end
  end

  defp web_address(url) do
    case URI.new(url) do
      {:ok, %URI{scheme: scheme, host: host}}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        :ok

      _ ->
        {:error, :not_a_web_address}
    end
  end

  defp html?(response) do
    response
    |> Req.Response.get_header("content-type")
    |> Enum.any?(&String.contains?(&1, "html"))
  end

  defp digest(bytes),
    do: :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower) |> binary_part(0, 32)

  defp req do
    Req.new(
      receive_timeout: 10_000,
      max_redirects: 5,
      decode_body: false,
      headers: [user_agent: "Mozilla/5.0 (compatible; bf.lol link preview)"]
    )
    |> Req.merge(Application.get_env(:bf, :link_preview_req_options, []))
  end
end
