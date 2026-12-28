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

  Links, `#hashtags` and `@handles` that resolve become facets. A link
  card becomes an external embed on the post the composer's review shows
  it on (see `Text.Bluesky.card_index/2`); its image is uploaded when it's
  under Bluesky's 1 MB limit.

  Deleting an Echo deletes each of its posts, replies first. Deleting a
  post that's already gone succeeds, so a delete that stopped partway is
  simply tried again.
  """
  @behaviour BrilliantFantastic.Thoughts.Publisher

  alias BrilliantFantastic.{Connections, Media, Repo}
  alias BrilliantFantastic.Connections.AtProto
  alias BrilliantFantastic.Thoughts.{Echo, Text}
  alias BrilliantFantastic.Thoughts.Publishers.Bluesky.Thread

  @thumb_limit 1_000_000

  @impl true
  def publish(%Echo{} = echo) do
    with {:ok, connection} <- session(),
         {:ok, echo, sent_before?} <- prepare(echo, connection) do
      if sent_before?,
        do: check_then_send(echo, connection),
        else: send_thread(echo, connection, upload_thumb?: false)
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
    with {:ok, embed} <- embed(echo.thought.link_card, connection),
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
    card_url = thought.link_card && thought.link_card.url
    service = connection.credentials["service"]

    texts = Text.Bluesky.thread(thought.body, card_url)

    parts =
      Thread.build(texts,
        did: connection.account_id,
        handle: connection.account_name,
        resolve_handle: &resolve_handle!(service, &1),
        embed: embed,
        embed_index: card_url && Text.Bluesky.card_index(texts, card_url)
      )

    {:ok, parts}
  catch
    {:resolve_failed, reason} -> {:error, "Couldn't look up a mention: #{describe(reason)}"}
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

  defp embed(nil, _connection), do: {:ok, nil}

  defp embed(card, connection) do
    with {:ok, thumb} <- upload_thumb(card, connection) do
      {:ok, Thread.external_embed(card, thumb)}
    end
  end

  defp upload_thumb(%{image_key: nil}, _connection), do: {:ok, nil}

  defp upload_thumb(%{image_key: key}, connection) do
    with {:ok, bytes} <- read_image(key) do
      # Too big for a card's image: the card goes without one.
      if byte_size(bytes) > @thumb_limit,
        do: {:ok, nil},
        else: upload_blob(bytes, MIME.from_path(key), connection)
    end
  end

  defp upload_blob(bytes, mime_type, connection) do
    %{"service" => service, "access_jwt" => access_jwt} = connection.credentials

    case AtProto.upload_blob(service, access_jwt, bytes, mime_type) do
      {:ok, blob} -> {:ok, blob}
      {:error, reason} -> {:error, "Couldn't upload the card's image: #{describe(reason)}"}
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
      {:error, :not_found} -> send_thread(echo, connection, upload_thumb?: true)
      {:error, reason} -> {:error, "Couldn't check whether it posted: #{describe(reason)}"}
    end
  end

  defp send_thread(echo, connection, opts) do
    with :ok <- reupload_thumb(echo, connection, opts[:upload_thumb?]),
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
  # uploads it again. The same bytes make the same blob, so the posts
  # don't change.
  defp reupload_thumb(echo, connection, true) do
    thumb = get_in(List.last(echo.parts).record, ["embed", "external", "thumb"])

    if thumb do
      with {:ok, _blob} <- upload_thumb(echo.thought.link_card, connection), do: :ok
    else
      :ok
    end
  end

  defp reupload_thumb(_echo, _connection, _upload?), do: :ok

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
