defmodule BrilliantFantastic.Thoughts.Publishers.Bluesky do
  @moduledoc """
  Sends an Echo to Bluesky as a thread, in one `applyWrites` call that
  makes every post or none.

  1. The first time, the posts are built (see `Publishers.Bluesky.Thread`)
     and saved in the Echo's `parts`, keys and all, before sending.
  2. A later attempt may follow a send whose result was unclear, so it first
     looks for the first post by its key. If it's there, the thread went out;
     if not, the same request is sent again. Bluesky refuses a key it
     already has, so nothing posts twice.

  Links, `#hashtags` and `@handles` that resolve become facets.

  A post has photos or a link card, not both, and photos win. A Thought's
  photos (up to 4) go on the first post as an images embed, with their
  alt text and aspect ratio, each made to fit Bluesky's 1 MB limit; its
  link then stays a link in the text. Otherwise a link card becomes an
  external embed on the post the composer's review shows it on (see
  `Text.Bluesky.card_index/2`); its image is uploaded when it's under the
  limit.

  A follow-up replies to the last post of the Echo of the Thought it
  follows, so the chain is one thread on Bluesky. That post is looked up
  first, for its CID and its thread's root; when it's no longer there, or
  the Thought it follows was never on Bluesky, the follow-up posts on its
  own.

  Deleting an Echo deletes each of its posts, replies first. Deleting a
  post that's already gone succeeds, so a delete that stopped partway is
  simply tried again.
  """
  @behaviour BrilliantFantastic.Thoughts.Publisher

  alias BrilliantFantastic.{Connections, Media, Repo, Thoughts}
  alias BrilliantFantastic.Connections.AtProto
  alias BrilliantFantastic.Thoughts.{Echo, Photo, Text}
  alias BrilliantFantastic.Thoughts.Publishers.Bluesky.Thread

  # Bluesky's limit for an image blob, a card's or a photo's.
  @blob_limit 1_000_000

  @impl true
  def publish(%Echo{} = echo) do
    with {:ok, connection} <- session(),
         {:ok, echo, sent_before?} <- prepare(echo, connection) do
      if sent_before?,
        do: check_then_send(echo, connection),
        else: send_thread(echo, connection, upload_again?: false)
    end
  end

  @impl true
  def delete(%Echo{} = echo) do
    case keys(echo) do
      [] ->
        :ok

      keys ->
        with {:ok, connection} <- session(), do: delete_posts(keys, connection)
    end
  end

  # The thread's posts, last first. An Echo saved without its parts has
  # only its first post's AT URI.
  defp keys(%Echo{parts: [_ | _] = parts}),
    do: parts |> Enum.map(& &1.key) |> Enum.reject(&is_nil/1) |> Enum.reverse()

  defp keys(%Echo{platform_id: "at://" <> _ = uri}), do: [uri |> String.split("/") |> List.last()]
  defp keys(%Echo{}), do: []

  defp delete_posts(keys, connection) do
    %{"service" => service, "access_jwt" => access_jwt} = connection.credentials

    Enum.reduce_while(keys, :ok, fn key, :ok ->
      case AtProto.delete_record(
             service,
             access_jwt,
             connection.account_id,
             Thread.collection(),
             key
           ) do
        :ok ->
          {:cont, :ok}

        {:error, :expired_token} ->
          {:halt, {:error, :reconnect_needed}}

        {:error, {:refused, body}} ->
          {:halt, {:error, {:refused, "Bluesky refused to delete it: #{message(body)}"}}}

        {:error, reason} ->
          {:halt, {:error, "Couldn't delete it from Bluesky: #{describe(reason)}"}}
      end
    end)
  end

  defp session do
    case Connections.bluesky_session() do
      {:ok, connection} -> {:ok, connection}
      {:error, :reconnect_needed} -> {:error, :reconnect_needed}
      {:error, reason} -> {:error, describe(reason)}
    end
  end

  # Builds and saves the posts, unless an earlier attempt already did.
  defp prepare(%Echo{parts: [_ | _]} = echo, _connection), do: {:ok, echo, true}

  defp prepare(echo, connection) do
    with {:ok, embed} <- embed(echo.thought, connection),
         {:ok, parts} <- build(echo.thought, embed, connection),
         {:ok, echo} <- echo |> Echo.changeset(%{parts: parts}) |> Repo.update() do
      {:ok, echo, false}
    else
      {:error, %Ecto.Changeset{} = changeset} ->
        {:error, "Couldn't save the posts: #{inspect(changeset.errors)}"}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp build(thought, embed, connection) do
    card = card(thought)
    card_url = card && card.url
    service = connection.credentials["service"]

    texts = Text.Bluesky.thread(thought.body, card_url)

    with {:ok, reply_to} <- reply_to(thought, connection) do
      parts =
        Thread.build(texts,
          did: connection.account_id,
          handle: connection.account_name,
          resolve_handle: &resolve_handle!(service, &1),
          embed: embed,
          embed_index: embed_index(thought, texts, card_url),
          reply_to: reply_to
        )

      {:ok, parts}
    end
  catch
    {:resolve_failed, reason} -> {:error, "Couldn't look up a mention: #{describe(reason)}"}
  end

  # The refs a follow-up replies to, or nil to post on its own.
  defp reply_to(thought, connection) do
    case thought |> Thoughts.followed_echo("bluesky") |> last_post() do
      nil -> {:ok, nil}
      uri -> look_up_parent(uri, connection)
    end
  end

  # The AT URI of an Echo's last post. A backfilled Echo has only its
  # first post's.
  defp last_post(nil), do: nil
  defp last_post(%Echo{parts: [_ | _] = parts}), do: List.last(parts).uri
  defp last_post(%Echo{platform_id: "at://" <> _ = uri}), do: uri
  defp last_post(%Echo{}), do: nil

  defp look_up_parent(uri, connection) do
    ["at:", "", repo, collection, key] = String.split(uri, "/")

    case AtProto.get_record(connection.credentials["service"], repo, collection, key) do
      {:ok, %{"uri" => uri, "cid" => cid} = record} ->
        parent = %{"uri" => uri, "cid" => cid}

        {:ok,
         %{"root" => get_in(record, ["value", "reply", "root"]) || parent, "parent" => parent}}

      {:error, :not_found} ->
        {:ok, nil}

      {:error, reason} ->
        {:error, "Couldn't find the post it follows up on: #{describe(reason)}"}
    end
  end

  # A mention of an account that doesn't exist stays plain text, but a
  # lookup that fails is tried again rather than losing the mention.
  defp resolve_handle!(service, handle) do
    case AtProto.resolve_handle(service, handle) do
      {:ok, did} -> did
      {:error, :not_found} -> nil
      {:error, reason} -> throw({:resolve_failed, reason})
    end
  end

  # Photos win over a link card.
  defp card(%{images: [_ | _]}), do: nil
  defp card(thought), do: thought.link_card

  defp embed_index(%{images: [_ | _]}, _texts, _card_url), do: 0
  defp embed_index(_thought, _texts, nil), do: nil
  defp embed_index(_thought, texts, card_url), do: Text.Bluesky.card_index(texts, card_url)

  defp embed(%{images: [_ | _] = images}, connection) do
    with {:ok, blobs} <- upload_photos(images, connection) do
      {:ok, Thread.images_embed(Enum.zip(images, blobs))}
    end
  end

  defp embed(%{link_card: nil}, _connection), do: {:ok, nil}

  defp embed(%{link_card: card}, connection) do
    with {:ok, thumb} <- upload_thumb(card, connection) do
      {:ok, Thread.external_embed(card, thumb)}
    end
  end

  defp upload_photos(images, connection) do
    Enum.reduce_while(images, {:ok, []}, fn image, {:ok, blobs} ->
      case upload_photo(image, connection) do
        {:ok, blob} -> {:cont, {:ok, blobs ++ [blob]}}
        error -> {:halt, error}
      end
    end)
  end

  defp upload_photo(image, connection) do
    with {:ok, bytes} <- read_photo(image.key),
         {:ok, jpeg} <- fit_photo(bytes) do
      upload_blob(jpeg, "image/jpeg", connection, "a photo")
    end
  end

  defp read_photo(key) do
    case Media.read(key) do
      {:ok, bytes} -> {:ok, bytes}
      {:error, reason} -> {:error, "Couldn't read a photo: #{inspect(reason)}"}
    end
  end

  defp fit_photo(bytes) do
    case Photo.fit(bytes, @blob_limit) do
      {:ok, jpeg} -> {:ok, jpeg}
      {:error, reason} -> {:error, {:refused, "A photo couldn't be made small enough: #{reason}"}}
    end
  end

  defp upload_thumb(%{image_key: nil}, _connection), do: {:ok, nil}

  defp upload_thumb(%{image_key: key}, connection) do
    with {:ok, bytes} <- read_image(key) do
      # Too big for a card's image: the card goes without one.
      if byte_size(bytes) > @blob_limit,
        do: {:ok, nil},
        else: upload_blob(bytes, MIME.from_path(key), connection, "the card's image")
    end
  end

  defp upload_blob(bytes, mime_type, connection, what) do
    %{"service" => service, "access_jwt" => access_jwt} = connection.credentials

    case AtProto.upload_blob(service, access_jwt, bytes, mime_type) do
      {:ok, blob} -> {:ok, blob}
      {:error, reason} -> {:error, "Couldn't upload #{what}: #{describe(reason)}"}
    end
  end

  defp read_image(key) do
    case Media.read(key) do
      {:ok, bytes} -> {:ok, bytes}
      {:error, reason} -> {:error, "Couldn't read the card's image: #{inspect(reason)}"}
    end
  end

  defp check_then_send(echo, connection) do
    [first | _] = echo.parts

    case AtProto.get_record(
           connection.credentials["service"],
           connection.account_id,
           Thread.collection(),
           first.key
         ) do
      {:ok, record} -> published(echo, record)
      {:error, :not_found} -> send_thread(echo, connection, upload_again?: true)
      {:error, reason} -> {:error, "Couldn't check whether it posted: #{describe(reason)}"}
    end
  end

  defp send_thread(echo, connection, opts) do
    with :ok <- reupload_blobs(echo, connection, opts[:upload_again?]),
         {:ok, response} <-
           AtProto.apply_writes(
             connection.credentials["service"],
             connection.credentials["access_jwt"],
             connection.account_id,
             Thread.writes(echo.parts)
           ) do
      published(echo, response)
    else
      {:error, {:refused, body}} -> {:error, {:refused, "Bluesky refused it: #{message(body)}"}}
      {:error, reason} when is_binary(reason) -> {:error, reason}
      {:error, reason} -> {:error, describe(reason)}
    end
  end

  # Bluesky drops an image no post uses within about an hour, so a retry
  # uploads the photos, or the card's image, again. The same bytes make
  # the same blob, so the posts don't change.
  defp reupload_blobs(echo, connection, true) do
    embed = Enum.find_value(echo.parts, & &1.record["embed"])

    case embed do
      %{"$type" => "app.bsky.embed.images"} ->
        with {:ok, _blobs} <- upload_photos(echo.thought.images, connection), do: :ok

      %{"external" => %{"thumb" => _thumb}} ->
        with {:ok, _blob} <- upload_thumb(echo.thought.link_card, connection), do: :ok

      _no_blob ->
        :ok
    end
  end

  defp reupload_blobs(_echo, _connection, _upload?), do: :ok

  defp published(echo, response) do
    [first | _] = echo.parts
    {:ok, %{url: first.url, platform_id: first.uri, response: response}}
  end

  defp describe(:expired_token), do: "Bluesky's session had expired"
  defp describe(:rate_limited), do: "Bluesky's rate limit was reached"
  defp describe({:http, status, body}), do: "Bluesky answered #{status}: #{message(body)}"

  defp describe(%{__exception__: true} = exception),
    do: "Couldn't reach Bluesky: #{Exception.message(exception)}"

  defp describe(reason), do: inspect(reason)

  defp message(%{"message" => message}) when is_binary(message), do: message
  defp message(%{"error" => error}) when is_binary(error), do: error
  defp message(body), do: inspect(body)
end
