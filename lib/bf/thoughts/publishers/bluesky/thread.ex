defmodule BrilliantFantastic.Thoughts.Publishers.Bluesky.Thread do
  @moduledoc """
  A Thought's posts as Bluesky records, ready for one `applyWrites` call.

  Each post gets its key and its CID before anything is sent, so every
  reply can name the posts above it and a retry can send the very same
  request. Posts are a millisecond apart, so Bluesky orders them.
  """

  alias BrilliantFantastic.Connections.AtProto.{ContentId, TimestampId}
  alias BrilliantFantastic.Thoughts.Text

  # Bluesky's own record type for a post. Other apps on the AT Protocol
  # store their records in their own collections.
  @collection "app.bsky.feed.post"

  @doc "The collection Bluesky posts are written to."
  @spec collection() :: String.t()
  def collection, do: @collection

  @doc """
  The thread's parts, one map per post with its `:key`, `:uri`, `:url`,
  `:cid` and `:record`.

  Options:

    * `:did` and `:handle`: the account's (required)
    * `:resolve_handle`: a handle's DID, or `nil`, for mentions (required)
    * `:embed`: an embed, such as a link card
    * `:embed_index`: which post (from 0) gets the embed (default the last)
    * `:reply_to`: for a follow-up, the `"root"` and `"parent"` refs of
      the post it replies to, so the whole thread continues that one
    * `:time`: when the first post was written (default now)
  """
  @spec build([String.t()], keyword()) :: [map()]
  def build(texts, opts) do
    did = Keyword.fetch!(opts, :did)
    handle = Keyword.fetch!(opts, :handle)
    resolve_handle = Keyword.fetch!(opts, :resolve_handle)
    embed = Keyword.get(opts, :embed)
    reply_to = Keyword.get(opts, :reply_to)
    time = Keyword.get_lazy(opts, :time, &DateTime.utc_now/0)

    # A Thought that's only a link card still makes one post.
    texts = if texts == [], do: [""], else: texts
    embed_index = Keyword.get(opts, :embed_index) || length(texts) - 1
    keys = TimestampId.generate(length(texts), time)

    texts
    |> Enum.zip(keys)
    |> Enum.with_index()
    |> Enum.reduce([], fn {{text, key}, index}, parts ->
      record =
        %{
          "$type" => @collection,
          "text" => text,
          "createdAt" => created_at(time, index),
          "langs" => ["en"]
        }
        |> put_unless_empty("facets", Text.Bluesky.facets(text, resolve_handle))
        |> put_unless_empty("reply", reply(parts, reply_to))
        |> put_unless_empty("embed", if(index == embed_index, do: embed))

      part = %{
        key: key,
        uri: "at://#{did}/#{@collection}/#{key}",
        url: "https://bsky.app/profile/#{handle}/post/#{key}",
        cid: ContentId.of(record),
        record: record
      }

      parts ++ [part]
    end)
  end

  @doc "The `applyWrites` creates for the parts."
  @spec writes([map()]) :: [map()]
  def writes(parts) do
    for part <- parts do
      %{
        "$type" => "com.atproto.repo.applyWrites#create",
        "collection" => @collection,
        "rkey" => part.key,
        "value" => part.record
      }
    end
  end

  @doc """
  A link card as an external embed. `thumb` is its uploaded image's blob,
  if it has one.
  """
  @spec external_embed(map(), map() | nil) :: map()
  def external_embed(card, thumb) do
    external =
      %{"uri" => card.url, "title" => card.title || "", "description" => card.description || ""}
      |> put_unless_empty("thumb", thumb)

    %{"$type" => "app.bsky.embed.external", "external" => external}
  end

  @doc """
  Photos as an images embed: each a `{image, blob}` pair of a
  `BrilliantFantastic.Thoughts.Image` and its uploaded blob, with its alt
  text, and its aspect ratio when its size is known.
  """
  @spec images_embed([{map(), map()}]) :: map()
  def images_embed(photos) do
    images =
      for {image, blob} <- photos do
        %{"alt" => image.alt || "", "image" => blob}
        |> put_unless_empty("aspectRatio", aspect_ratio(image))
      end

    %{"$type" => "app.bsky.embed.images", "images" => images}
  end

  defp aspect_ratio(%{width: width, height: height})
       when is_integer(width) and is_integer(height),
       do: %{"width" => width, "height" => height}

  defp aspect_ratio(_image), do: nil

  # The first post is the root, unless the thread replies to another
  # post, whose root it shares; the one just above is the parent.
  defp reply([], reply_to), do: reply_to

  defp reply([first | _] = parts, reply_to) do
    root = if reply_to, do: reply_to["root"], else: ref(first)
    %{"root" => root, "parent" => ref(List.last(parts))}
  end

  defp ref(part), do: %{"uri" => part.uri, "cid" => part.cid}

  # Always with milliseconds, as 2026-12-27T20:00:00.000Z.
  defp created_at(time, index) do
    time = DateTime.add(time, index, :millisecond)
    {microsecond, _precision} = time.microsecond

    DateTime.to_iso8601(%{time | microsecond: {div(microsecond, 1000) * 1000, 3}})
  end

  defp put_unless_empty(map, _key, value) when value in [nil, []], do: map
  defp put_unless_empty(map, key, value), do: Map.put(map, key, value)
end
