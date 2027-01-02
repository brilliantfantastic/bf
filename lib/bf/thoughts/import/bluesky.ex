defmodule BrilliantFantastic.Thoughts.Import.Bluesky do
  @moduledoc """
  Imports a post an admin wrote on Bluesky first as a Thought, so the site
  stays the copy of record.

  `import_post/1` takes the post's bsky.app address or its AT URI. It
  reads the post from Bluesky's public AppView (`app.bsky.feed.getPostThread`,
  no sign-in needed), as the old backfill did, copies its media to the
  media bucket, and saves the Thought with a `published` Bluesky Echo in
  one transaction. It queues no Echo jobs: nothing is posted anywhere.

  An admin imports a post by its address, and `Workers.ImportBlueskyPosts`
  imports new ones on its own every few minutes.

  ## What comes in

    * **Text**: each post's text, with shortened links put back in full
      (see `Post`).
    * **A thread**: an admin's own replies to the post, followed down one
      at a time (the earliest, when there are several), come in with it
      as one Thought, the posts' texts joined by `---` lines. The Echo's
      parts are the posts, so a later follow-up replies to the last one.
      Only the thread's first post can be imported: a post that replies
      to another of the admin's posts that isn't on the site is refused,
      since importing it alone would split the thread in two.
    * **A reply** to a post of a Thought's Bluesky Echo becomes a follow-up.
      Like one written on the site, it follows the last Thought in that
      chain (see `Thoughts.to_follow/1`), or stands alone when that
      Thought was deleted.
    * **Media**: photos (from an images embed or a gallery), a video and
      its poster, a link card's image, and a quoted post's avatar and
      image are copied. Photos go through
      `Photo.store/1`, which keeps the original too; a video and its
      poster get a new UUID key; images are keyed by their contents
      (`LinkPreview.CardImage`). A thread's photos are all kept; its
      first video, link card and quote are.
    * **Number and date**: the Thought gets the next number, as any new
      Thought does, and the date the post was written. So an import of
      an older post is numbered after newer Thoughts.

  ## What's refused

    * a post by another account than the connected one (or
      `config :bf, :bluesky` `:handle` when Bluesky isn't connected)
    * a reply to anyone else's post
    * a post already on the site, as the first post or any part of an Echo
    * a post Bluesky can't find

  If copying any media fails, nothing is saved and what was copied is
  deleted again; the error says which.
  """
  require Logger

  alias BrilliantFantastic.{Connections, Media, Repo, Thoughts}
  alias BrilliantFantastic.Connections.{AtProto, Connection}
  alias BrilliantFantastic.Media.Bucket
  alias BrilliantFantastic.Thoughts.{Echo, Photo, Thought}
  alias BrilliantFantastic.Thoughts.Import.Bluesky.Post
  alias BrilliantFantastic.Thoughts.LinkPreview.CardImage

  import Ecto.Query

  @collection "app.bsky.feed.post"
  @thread_view "app.bsky.feed.defs#threadViewPost"
  # How far down a thread to look for an admin's own replies.
  @depth 100
  @key ~r/\A[A-Za-z0-9._:~-]{1,512}\z/

  @doc """
  Imports a Bluesky post, given its bsky.app address or AT URI, as a new
  Thought. Returns the Thought, or an error message for an admin.
  """
  @spec import_post(String.t()) :: {:ok, Thought.t()} | {:error, String.t()}
  def import_post(address) do
    with {:ok, actor, key} <- parse(address),
         {:ok, account} <- account(),
         {:ok, did} <- own_did(actor, account),
         uri = "at://#{did}/#{@collection}/#{key}",
         :ok <- not_on_site(uri),
         {:ok, thread} <- fetch_thread(uri),
         {:ok, follows} <- follows(thread["post"], did),
         posts = own_thread(thread, did),
         {:ok, attrs, stored} <- copy_media(posts, account) do
      case insert(posts, attrs, follows) do
        {:ok, thought} ->
          {:ok, thought}

        {:error, message} ->
          delete_stored(stored)
          {:error, message}
      end
    end
  end

  ## The address

  defp parse(address) when is_binary(address) do
    address = String.trim(address)

    case URI.parse(address) do
      %URI{scheme: "https", host: host, path: "/profile/" <> rest}
      when host in ["bsky.app", "www.bsky.app"] ->
        rest |> String.trim_trailing("/") |> String.split("/") |> post_path()

      %URI{scheme: "at"} ->
        "at://" <> rest = address
        rest |> String.split("/") |> at_path()

      _other ->
        not_a_post()
    end
  end

  defp post_path([actor, "post", key]), do: actor_and_key(actor, key)
  defp post_path(_path), do: not_a_post()

  defp at_path([actor, @collection, key]), do: actor_and_key(actor, key)
  defp at_path(_path), do: not_a_post()

  defp actor_and_key(actor, key) do
    if actor != "" and Regex.match?(@key, key),
      do: {:ok, URI.decode(actor), key},
      else: not_a_post()
  end

  defp not_a_post,
    do:
      {:error,
       "That isn't a Bluesky post's address. Paste one like https://bsky.app/profile/…/post/…"}

  ## The account

  # The connected account, or the configured handle's when Bluesky isn't
  # connected. `pds` holds the account's blobs, such as its videos.
  defp account do
    config = Application.get_env(:bf, :bluesky, [])

    case Connections.get_connection(:bluesky) do
      %Connection{account_id: "did:" <> _ = did} = connection ->
        {:ok,
         %{
           did: did,
           handle: connection.account_name,
           pds: (connection.credentials || %{})["service"] || config[:service]
         }}

      _not_connected ->
        case Connections.resolve_bluesky_handle(config[:handle]) do
          {:ok, "did:" <> _ = did} ->
            {:ok, %{did: did, handle: config[:handle], pds: config[:service]}}

          {:ok, nil} ->
            {:error, "Couldn't find the site's Bluesky account, @#{config[:handle]}."}

          {:error, reason} ->
            {:error, "Couldn't reach Bluesky: #{describe(reason)}"}
        end
    end
  end

  defp own_did(actor, account) do
    did =
      cond do
        String.starts_with?(actor, "did:") -> {:ok, actor}
        String.downcase(actor) == String.downcase(account.handle || "") -> {:ok, account.did}
        true -> resolve(actor)
      end

    case did do
      {:ok, did} when did == account.did ->
        {:ok, did}

      {:ok, _other} ->
        {:error,
         "That post is by another account. Only posts by @#{account.handle} can be imported."}

      {:error, message} ->
        {:error, message}
    end
  end

  defp resolve(handle) do
    case Connections.resolve_bluesky_handle(handle) do
      {:ok, nil} -> {:error, "Couldn't find the Bluesky account @#{handle}."}
      {:ok, did} -> {:ok, did}
      {:error, reason} -> {:error, "Couldn't reach Bluesky: #{describe(reason)}"}
    end
  end

  ## The site's Echoes

  defp not_on_site(uri) do
    case echoed(uri) do
      nil ->
        :ok

      %Thought{deleted_at: nil, number: number} ->
        {:error, "Already on the site as Thought ##{number}."}

      %Thought{number: number} ->
        {:error, "That post was Thought ##{number}, which was deleted."}
    end
  end

  # The Thought whose Bluesky Echo has the post, as its first post or any
  # part. An Echo deleted from Bluesky doesn't count.
  defp echoed(uri) do
    Echo
    |> join(:inner, [e], t in assoc(e, :thought))
    |> where([e], e.platform == "bluesky" and e.state != :deleted)
    |> where([e], e.platform_id == ^uri or fragment("? @> ?", e.parts, ^[%{uri: uri}]))
    |> order_by([_e, t], desc: t.number)
    |> limit(1)
    |> select([_e, t], t)
    |> Repo.one()
  end

  ## Reading the post

  defp fetch_thread(uri) do
    appview = Application.get_env(:bf, :bluesky, [])[:appview]

    case AtProto.get_post_thread(appview, uri, @depth) do
      {:ok, %{"$type" => @thread_view, "post" => %{}} = thread} -> {:ok, thread}
      {:ok, _not_found_or_blocked} -> not_found()
      {:error, :not_found} -> not_found()
      {:error, reason} -> {:error, "Couldn't read the post from Bluesky: #{describe(reason)}"}
    end
  end

  defp not_found, do: {:error, "Couldn't find that post on Bluesky. It may have been deleted."}

  # The Thought a reply follows up on, or nil for a post that isn't a reply.
  defp follows(post, did) do
    case get_in(post, ["record", "reply", "parent", "uri"]) do
      nil -> {:ok, nil}
      parent -> follows_parent(echoed(parent), author(parent) == did)
    end
  end

  defp follows_parent(%Thought{id: id}, _own?), do: {:ok, Thoughts.to_follow(id)}

  defp follows_parent(nil, true) do
    {:error,
     "That post replies to another of your posts that isn't on the site. Import the first post of the thread instead."}
  end

  defp follows_parent(nil, false) do
    {:error,
     "That post replies to someone else's post. Only your own posts, and replies to Thoughts, can be imported."}
  end

  defp author("at://" <> rest), do: rest |> String.split("/") |> hd()
  defp author(_uri), do: nil

  # The post, then the admin's own replies down the thread. A reply
  # already on the site ends it.
  defp own_thread(view, did) do
    next =
      (view["replies"] || [])
      |> Enum.filter(&(&1["$type"] == @thread_view and &1["post"]["author"]["did"] == did))
      |> Enum.reject(&echoed(&1["post"]["uri"]))
      |> Enum.min_by(&created_at_key/1, fn -> nil end)

    case next do
      nil -> [view["post"]]
      reply -> [view["post"] | own_thread(reply, did)]
    end
  end

  defp created_at_key(view) do
    case Post.created_at(view["post"]) do
      nil -> 0
      time -> DateTime.to_unix(time)
    end
  end

  ## Copying media

  # Each step copies one file, or a file and its poster, and names what
  # it stored that's the Thought's alone, to delete if a later step fails.
  # Keys made from an image's contents may be shared, so they stay.
  defp copy_media(posts, account) do
    media = Enum.map(posts, &Post.media/1)
    images = Enum.flat_map(media, & &1.images)
    video = Enum.find_value(media, & &1.video)
    card = Enum.find_value(media, & &1.card)
    quoted = Enum.find_value(media, & &1.quote)
    count = length(images)

    steps =
      images
      |> Enum.with_index(1)
      |> Enum.map(fn {image, index} -> fn -> copy_photo(image, index, count) end end)
      |> Kernel.++([
        fn -> copy_video(video, account) end,
        fn -> copy_card(card) end,
        fn -> copy_quote(quoted) end
      ])

    Enum.reduce_while(steps, {:ok, %{images: []}, []}, fn step, {:ok, attrs, stored} ->
      case step.() do
        {:ok, {:images, image}, keys} ->
          {:cont, {:ok, %{attrs | images: attrs.images ++ [image]}, stored ++ keys}}

        {:ok, {field, value}, keys} ->
          {:cont, {:ok, Map.put(attrs, field, value), stored ++ keys}}

        {:error, message} ->
          delete_stored(stored)
          {:halt, {:error, message}}
      end
    end)
  end

  defp copy_photo(image, index, count) do
    what = if count == 1, do: "the photo", else: "photo #{index} of #{count}"

    with {:ok, bytes} <- download(image.url, what),
         {:ok, stored} <- stored(Photo.store(bytes), what) do
      {:ok, {:images, Map.put(stored, :alt, image.alt)},
       [{:uploads, original(stored.key)}, {:media, stored.key}]}
    end
  end

  defp original(key), do: String.replace_suffix(key, ".jpg", "/original.jpg")

  defp copy_video(nil, _account), do: {:ok, {:video, nil}, []}

  defp copy_video(video, account) do
    id = Ecto.UUID.generate()
    key = "thoughts/videos/#{id}.mp4"
    poster_key = "thoughts/videos/#{id}.jpg"

    with {:ok, bytes} <- blob(account, video.cid),
         {:ok, poster} <- download(video.poster_url, "the video's poster"),
         {:ok, %{jpeg: jpeg}} <- stored(Photo.process(poster), "the video's poster"),
         {:ok, bucket} <- stored(Media.bucket_options(:media), "the video"),
         :ok <- put(key, bytes, "video/mp4", bucket, "the video"),
         :ok <- put(poster_key, jpeg, "image/jpeg", bucket, "the video's poster", [key]) do
      {:ok, {:video, %{key: key, poster_key: poster_key, alt: video.alt}},
       [{:media, key}, {:media, poster_key}]}
    end
  end

  defp blob(_account, nil),
    do: {:error, "Couldn't copy the video: Bluesky didn't say which it is."}

  defp blob(account, cid) do
    case AtProto.get_blob(account.pds, account.did, cid) do
      {:ok, bytes} -> {:ok, bytes}
      {:error, reason} -> {:error, "Couldn't copy the video: #{describe(reason)}"}
    end
  end

  # A failed put of the poster deletes the video put before it.
  defp put(key, bytes, type, bucket, what, put_before \\ []) do
    case Bucket.put(key, bytes, type, bucket) do
      :ok ->
        :ok

      {:error, reason} ->
        Enum.each(put_before, &Bucket.delete(&1, bucket))
        {:error, "Couldn't copy #{what}: #{describe_bucket(reason)}"}
    end
  end

  defp copy_card(nil), do: {:ok, {:link_card, nil}, []}

  defp copy_card(card) do
    with {:ok, image_key} <- card_image(card.image_url, "cards", "the link card's image") do
      {:ok, {:link_card, card |> Map.delete(:image_url) |> Map.put(:image_key, image_key)}, []}
    end
  end

  defp copy_quote(nil), do: {:ok, {:quote, nil}, []}

  defp copy_quote(quoted) do
    with {:ok, avatar_key} <- card_image(quoted.avatar_url, "avatars", "the quoted post's avatar"),
         {:ok, image_key} <- card_image(quoted.image_url, "quotes", "the quoted post's image") do
      attrs =
        quoted
        |> Map.drop([:avatar_url, :image_url])
        |> Map.merge(%{avatar_key: avatar_key, image_key: image_key})

      {:ok, {:quote, attrs}, []}
    end
  end

  defp card_image(nil, _folder, _what), do: {:ok, nil}

  defp card_image(url, folder, what) do
    with {:ok, bytes} <- download(url, what) do
      stored(CardImage.store(bytes, folder), what)
    end
  end

  defp stored({:ok, value}, _what), do: {:ok, value}

  defp stored({:error, :not_configured}, what),
    do: {:error, "Couldn't copy #{what}: the media bucket's access key isn't set."}

  defp stored({:error, :unreadable}, what),
    do: {:error, "Couldn't copy #{what}: it couldn't be read as an image."}

  defp stored({:error, reason}, what),
    do: {:error, "Couldn't copy #{what}: #{describe_bucket(reason)}"}

  defp download(url, what) when is_binary(url) do
    case Req.get(req(), url: url) do
      {:ok, %Req.Response{status: 200, body: bytes}} ->
        {:ok, bytes}

      {:ok, %Req.Response{status: status}} ->
        {:error, "Couldn't copy #{what}: Bluesky answered #{status}."}

      {:error, exception} ->
        {:error, "Couldn't copy #{what}: #{describe(exception)}"}
    end
  end

  defp download(_url, what),
    do: {:error, "Couldn't copy #{what}: Bluesky didn't give its address."}

  defp req do
    Req.new(receive_timeout: 30_000, decode_body: false, retry: :transient)
    |> Req.merge(Application.get_env(:bf, :bluesky_import_req_options, []))
  end

  # Best effort: a file left behind costs a little storage, nothing more.
  defp delete_stored([]), do: :ok

  defp delete_stored(stored) do
    for {bucket, key} <- stored do
      with {:ok, opts} <- Media.bucket_options(bucket),
           :ok <- Bucket.delete(key, opts) do
        :ok
      else
        error -> Logger.warning("Couldn't delete #{key} after a failed import: #{inspect(error)}")
      end
    end

    :ok
  end

  ## Saving

  defp insert([first | _] = posts, attrs, follows) do
    body =
      posts
      |> Enum.map(&Post.text(&1["record"] || %{}))
      |> Enum.reject(&(String.trim(&1) == ""))
      |> Enum.join("\n---\n")

    Repo.transact(fn ->
      thought_attrs =
        Map.merge(attrs, %{
          number: Thoughts.next_number(),
          published_at: Post.created_at(first),
          body: body
        })

      with {:ok, thought} <-
             %Thought{follows_id: follows && follows.id}
             |> Thought.changeset(thought_attrs)
             |> Repo.insert(),
           {:ok, echo} <-
             %Echo{thought_id: thought.id}
             |> Echo.changeset(%{
               platform: "bluesky",
               state: :published,
               url: Post.url(first),
               platform_id: first["uri"],
               parts: Enum.map(posts, &part/1)
             })
             |> Repo.insert() do
        {:ok, %{thought | echoes: [echo]}}
      end
    end)
    |> case do
      {:ok, thought} -> {:ok, thought}
      {:error, changeset} -> {:error, "Couldn't save it: #{errors(changeset)}"}
    end
  end

  defp part(post) do
    %{
      key: Post.key(post["uri"]),
      uri: post["uri"],
      url: Post.url(post),
      cid: post["cid"],
      record: post["record"]
    }
  end

  defp errors(%Ecto.Changeset{} = changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(fn {message, _opts} -> message end)
    |> inspect()
  end

  defp errors(reason), do: inspect(reason)

  # `cond` rather than clauses: what a failure can be is wider than the
  # callers' specs say, so the last case stays.
  defp describe(reason) do
    cond do
      match?({:http, _status, _body}, reason) ->
        {:http, status, body} = reason
        "Bluesky answered #{status}: #{message(body)}"

      is_exception(reason) ->
        Exception.message(reason)

      true ->
        inspect(reason)
    end
  end

  defp describe_bucket(reason) do
    case reason do
      {:http, status, _body} -> "the media bucket answered #{status}"
      _other -> describe(reason)
    end
  end

  defp message(%{"message" => message}) when is_binary(message), do: message
  defp message(%{"error" => error}) when is_binary(error), do: error
  defp message(body), do: inspect(body)
end
