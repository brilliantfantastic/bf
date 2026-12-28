defmodule BrilliantFantastic.Thoughts.LinkPreview do
  @moduledoc """
  Makes a Thought's link card from the linked page's Open Graph tags.

  `fetch/1` reads the page with Req. `copy_image/1` copies the card's
  image to the media bucket, so the card doesn't change or break when the
  linked site does. The copy is resized to at most 1200 pixels wide, saved
  as WebP, and stored under a key made from its contents, so copying the
  same image twice stores it once.
  """
  require Logger

  alias BrilliantFantastic.Media
  alias BrilliantFantastic.Media.Bucket

  @max_title 300
  @max_description 1000
  @image_width 1200

  @type preview :: %{
          url: String.t(),
          title: String.t(),
          description: String.t(),
          image_url: String.t() | nil
        }

  @doc """
  Reads a page's Open Graph tags (falling back to its `<title>`, its
  description and its Twitter tags). Returns `{:error, :no_preview}` when
  the page has no title to show.
  """
  @spec fetch(String.t()) :: {:ok, preview()} | {:error, term()}
  def fetch(url) do
    with :ok <- web_address(url),
         {:ok, %Req.Response{status: 200} = response} <- Req.get(req(), url: url),
         true <- html?(response) || {:error, :not_html} do
      case parse(response.body, url) do
        %{title: ""} -> {:error, :no_preview}
        preview -> {:ok, preview}
      end
    else
      {:ok, %Req.Response{status: status}} -> {:error, {:http, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "The preview a page's HTML gives, with relative image addresses made whole."
  @spec parse(String.t(), String.t()) :: preview()
  def parse(html, url) do
    tags = meta_tags(html)
    pick = fn names -> Enum.find_value(names, "", &present(tags[&1])) end

    image =
      case pick.(["og:image:secure_url", "og:image", "og:image:url", "twitter:image"]) do
        "" -> nil
        image -> url |> URI.merge(image) |> to_string()
      end

    %{
      url: url,
      title:
        (present(pick.(["og:title", "twitter:title"])) || title_tag(html) || "")
        |> String.slice(0, @max_title),
      description:
        pick.(["og:description", "twitter:description", "description"])
        |> String.slice(0, @max_description),
      image_url: image
    }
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

  # Every <meta> tag's property or name, lowercased, with its content. The
  # first tag with a name wins.
  defp meta_tags(html) do
    ~r/<meta\s[^>]*>/i
    |> Regex.scan(html)
    |> Enum.reduce(%{}, fn [tag], tags ->
      attrs = attributes(tag)

      case {attrs["property"] || attrs["name"], attrs["content"]} do
        {name, content} when is_binary(name) and is_binary(content) ->
          Map.put_new(tags, String.downcase(name), decode(content))

        _ ->
          tags
      end
    end)
  end

  defp attributes(tag) do
    ~r/([a-zA-Z:_-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/
    |> Regex.scan(tag)
    |> Map.new(fn [_all, name | values] ->
      {String.downcase(name), Enum.find(values, "", &(&1 != ""))}
    end)
  end

  defp title_tag(html) do
    case Regex.run(~r/<title[^>]*>(.*?)<\/title>/is, html) do
      [_, title] -> title |> decode() |> present()
      nil -> nil
    end
  end

  @entities %{
    "amp" => "&",
    "lt" => "<",
    "gt" => ">",
    "quot" => "\"",
    "apos" => "'",
    "nbsp" => " ",
    "mdash" => "—",
    "ndash" => "–",
    "hellip" => "…",
    "rsquo" => "’",
    "lsquo" => "‘",
    "rdquo" => "”",
    "ldquo" => "“"
  }

  defp decode(text) do
    ~r/&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);/
    |> Regex.replace(text, fn whole, entity ->
      case entity do
        "#x" <> hex -> codepoint(String.to_integer(hex, 16), whole)
        "#" <> decimal -> codepoint(String.to_integer(decimal), whole)
        name -> Map.get(@entities, name, whole)
      end
    end)
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  defp codepoint(code, whole) do
    <<code::utf8>>
  rescue
    ArgumentError -> whole
  end

  defp present(value) when is_binary(value) and value != "", do: value
  defp present(_value), do: nil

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
