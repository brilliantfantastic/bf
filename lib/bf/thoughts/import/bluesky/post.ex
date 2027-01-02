defmodule BrilliantFantastic.Thoughts.Import.Bluesky.Post do
  @moduledoc """
  Reads a Bluesky post as `app.bsky.feed.getPostThread` shows it: its
  text with its links, when it was written, its address, and the media
  a Thought needs copied. Makes no requests; `Import.Bluesky` does.

  A post's text holds links as Bluesky shows them, often shortened
  (`github.com/jwright/sp...`), with the full address in a link facet.
  `text/1` puts the full address back, so the site links it. A link whose
  text is words rather than an address keeps its words, with the address
  after them in brackets. Mentions and hashtags stay as they're written.
  """

  @link "app.bsky.richtext.facet#link"
  @gallery_image "app.bsky.embed.gallery#viewImage"

  @doc "The post's text, with each link's full address put back."
  @spec text(map()) :: String.t()
  def text(record) do
    text = record["text"] || ""

    record
    |> Map.get("facets", [])
    |> List.wrap()
    |> Enum.flat_map(&link(&1, byte_size(text)))
    |> Enum.sort()
    |> Enum.reduce({[], 0}, fn {start, stop, uri}, {parts, at} ->
      if start < at do
        # Overlapping facets: keep the first.
        {parts, at}
      else
        shown = binary_part(text, start, stop - start)
        {[written(shown, uri), binary_part(text, at, start - at) | parts], stop}
      end
    end)
    |> then(fn {parts, at} -> [binary_part(text, at, byte_size(text) - at) | parts] end)
    |> Enum.reverse()
    |> IO.iodata_to_binary()
  end

  defp link(
         %{"index" => %{"byteStart" => start, "byteEnd" => stop}, "features" => features},
         size
       )
       when is_integer(start) and is_integer(stop) and 0 <= start and start < stop and
              stop <= size do
    case Enum.find(List.wrap(features), &(&1["$type"] == @link)) do
      %{"uri" => uri} when is_binary(uri) -> [{start, stop, uri}]
      _other -> []
    end
  end

  defp link(_facet, _size), do: []

  # Bluesky shows a long link without its scheme and cut short.
  defp written(shown, uri) do
    bare = shown |> String.trim_trailing("...") |> String.trim_trailing("…") |> bare()

    if bare != "" and String.starts_with?(bare(uri), bare),
      do: uri,
      else: "#{shown} (#{uri})"
  end

  defp bare(address), do: String.replace(address, ~r{\A(https?://)?(www\.)?}, "")

  @doc """
  When the post was written, to the second: its `createdAt`, or when
  Bluesky saw it if that can't be read.
  """
  @spec created_at(map()) :: DateTime.t() | nil
  def created_at(post) do
    Enum.find_value([post["record"]["createdAt"], post["indexedAt"]], fn time ->
      case is_binary(time) && DateTime.from_iso8601(time) do
        {:ok, datetime, _offset} -> DateTime.truncate(datetime, :second)
        _other -> nil
      end
    end)
  end

  @doc "The post's record key, the last part of its AT URI."
  @spec key(String.t()) :: String.t()
  def key(uri), do: uri |> String.split("/") |> List.last()

  @doc "Where people see the post on bsky.app."
  @spec url(map()) :: String.t()
  def url(post),
    do: "https://bsky.app/profile/#{post["author"]["handle"]}/post/#{key(post["uri"])}"

  @doc """
  What the post shows besides its text, as `app.bsky.embed.*#view`s give
  it, with the addresses to copy its media from:

    * `:images`: photos, each `%{url: fullsize, alt: alt}`, from an images
      embed or a gallery (`app.bsky.embed.gallery#view`, Bluesky's newer
      one for more photos). A gallery item that isn't a photo is left out.
    * `:video`: `%{cid:, poster_url:, alt:}`, or nil
    * `:card`: a link card, `%{url:, title:, description:, image_url:}`, or nil
    * `:quote`: the post it quotes, or nil (see `quoted/1`)

  A quote post with photos or a video (`recordWithMedia`) has both.
  """
  @spec media(map()) :: map()
  def media(post) do
    Map.merge(%{images: [], video: nil, card: nil, quote: nil}, embed(post["embed"]))
  end

  defp embed(%{"$type" => "app.bsky.embed.images#view", "images" => images}) do
    %{images: Enum.map(images, &photo/1)}
  end

  defp embed(%{"$type" => "app.bsky.embed.gallery#view", "items" => items}) do
    %{images: for(%{"$type" => @gallery_image} = item <- items, do: photo(item))}
  end

  defp embed(%{"$type" => "app.bsky.embed.video#view"} = video) do
    %{video: %{cid: video["cid"], poster_url: video["thumbnail"], alt: video["alt"] || ""}}
  end

  defp embed(%{"$type" => "app.bsky.embed.external#view", "external" => external}) do
    %{
      card: %{
        url: external["uri"],
        title: external["title"] || "",
        description: external["description"] || "",
        image_url: external["thumb"]
      }
    }
  end

  defp embed(%{"$type" => "app.bsky.embed.record#view", "record" => record}),
    do: %{quote: quoted(record)}

  defp embed(%{"$type" => "app.bsky.embed.recordWithMedia#view"} = view) do
    view["media"]
    |> embed()
    |> Map.put(:quote, quoted(view["record"]["record"]))
  end

  defp embed(_none), do: %{}

  defp photo(image), do: %{url: image["fullsize"], alt: image["alt"] || ""}

  @doc """
  The post a quote post quotes, as `QuoteThought` attributes plus the
  addresses of its author's avatar and its first photo or video
  thumbnail. Nil when it isn't a post anyone can see: deleted, blocked,
  detached, or a feed or list rather than a post.
  """
  @spec quoted(map() | nil) :: map() | nil
  def quoted(%{"$type" => "app.bsky.embed.record#viewRecord", "value" => value} = record) do
    author = record["author"]
    name = present(author["displayName"]) || author["handle"]
    {image_url, image_alt, video?} = quoted_image(List.first(record["embeds"] || []))

    %{
      url: url(record),
      name: name,
      handle: author["handle"],
      published_at: created_at(%{"record" => value, "indexedAt" => record["indexedAt"]}),
      text: text(value),
      avatar_url: author["avatar"],
      image_url: image_url,
      image_alt: present(image_alt) || (image_url && "From the post by #{name}") || "",
      video: video?
    }
  end

  def quoted(_not_a_post), do: nil

  defp quoted_image(%{"$type" => "app.bsky.embed.images#view", "images" => [image | _]}),
    do: {image["fullsize"], image["alt"], false}

  defp quoted_image(%{"$type" => "app.bsky.embed.gallery#view", "items" => items}) do
    case Enum.find(items, &(&1["$type"] == @gallery_image)) do
      nil -> {nil, nil, false}
      image -> {image["fullsize"], image["alt"], false}
    end
  end

  defp quoted_image(%{"$type" => "app.bsky.embed.video#view"} = video),
    do: {video["thumbnail"], video["alt"], true}

  defp quoted_image(%{"$type" => "app.bsky.embed.external#view", "external" => external}),
    do: {external["thumb"], nil, false}

  defp quoted_image(%{"$type" => "app.bsky.embed.recordWithMedia#view", "media" => media}),
    do: quoted_image(media)

  defp quoted_image(_none), do: {nil, nil, false}

  defp present(value) when is_binary(value) and value != "", do: value
  defp present(_value), do: nil
end
