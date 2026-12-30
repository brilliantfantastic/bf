defmodule BrilliantFantastic.Thoughts.Publishers.LinkedIn do
  @moduledoc """
  Sends an Echo to LinkedIn as one post on the connected member's feed.

  LinkedIn can't be asked whether a post went out: reading posts back
  needs a permission self-serve apps don't get. So the post is saved in
  the Echo's `parts` just before it's sent, and taken off again whenever
  LinkedIn clearly didn't make it:

    * LinkedIn answers that it couldn't make it now (a 429 or a 5xx), or
      was never reached: it's tried again, up to 5 attempts.
    * LinkedIn turns it down, or the token has stopped working: it fails
      at once.
    * No answer comes within 60 seconds: it's `uncertain`, for an admin to
      say whether it posted.

  An attempt that finds the post still saved follows one that stopped
  before it knew (the site restarted mid-send, say), so it's `uncertain`
  too rather than risking posting twice.

  The text is escaped for LinkedIn and its `#hashtags` linked (see
  `Text.LinkedIn.commentary/2`).

  A post has photos or an article, not both, and photos win. One photo
  makes an image post and two to four a multi-image post, each uploaded
  with its alt text before the post is made; the link then stays in the
  text. Otherwise a link card becomes an article, its image converted to
  JPEG (LinkedIn doesn't take WebP) and uploaded as the thumbnail. Uploads
  come before the post, so an attempt that stops during them hasn't
  posted, and the next one uploads again.

  A follow-up is a post of its own, ending with a link to the post of the
  Thought it follows, when that one is on LinkedIn. Once the connection
  is granted the permission to comment (see
  `BrilliantFantastic.Connections.linkedin_comments?/1`), it's a comment
  on the first post of its chain instead (see `comment_on/1`). A comment
  is plain text with every link kept. It has no photos or card, so a
  follow-up with photos links back to the Thought. It's saved and sent by
  the same rules as a post. Its `platform_id` is the comment's URN, and
  its saved body keeps the post it's on, as `object`, which deleting it
  needs.

  Deleting an Echo deletes its post by the URN saved in `platform_id`.
  One with no URN but a saved post may be on LinkedIn under a name we
  don't know, so an admin removes it by hand; one with neither was never
  sent.
  """
  @behaviour BrilliantFantastic.Thoughts.Publisher

  require Logger

  alias BrilliantFantastic.{Connections, Media, Repo, Thoughts}
  alias BrilliantFantastic.Connections.LinkedIn
  alias BrilliantFantastic.Thoughts.{Echo, Text}

  # How many times, and how far apart, to ask whether an uploaded image is
  # ready for a post to show.
  @image_checks 10
  @image_check_interval 1_000

  @impl true
  def publish(%Echo{parts: [_ | _]}) do
    {:error, {:uncertain, "An earlier attempt stopped before LinkedIn answered"}}
  end

  def publish(%Echo{} = echo) do
    with {:ok, connection} <- Connections.linkedin_session() do
      followed = Thoughts.followed_echo(echo.thought, "linkedin")

      case Connections.linkedin_comments?(connection) && comment_on(followed) do
        post_urn when is_binary(post_urn) -> publish_comment(echo, post_urn, connection)
        _post -> publish_post(echo, connection, followed && followed.url)
      end
    end
  end

  defp publish_post(echo, connection, follows_url) do
    with {:ok, content} <- content(echo.thought, connection),
         post = post(echo.thought, content, connection.account_id, follows_url),
         {:ok, echo} <- save_post(echo, post) do
      send_post(echo, post, connection)
    end
  end

  defp publish_comment(echo, post_urn, connection) do
    comment = comment(echo.thought, post_urn, connection.account_id)

    with {:ok, echo} <- save_post(echo, comment) do
      send_comment(echo, post_urn, comment, connection)
    end
  end

  @doc """
  The URN of the post a follow-up to this Echo comments on: the Echo's own
  post, or for a comment, the post it's on. Nil when there's none to
  comment on, so the follow-up is a post of its own.
  """
  @spec comment_on(Echo.t() | nil) :: String.t() | nil
  def comment_on(%Echo{platform_id: "urn:li:comment:" <> _, parts: [%{record: record} | _]}),
    do: object(record)

  def comment_on(%Echo{platform_id: "urn:li:" <> _ = urn}),
    do: if(Regex.match?(~r/^urn:li:(share|ugcPost):\d+$/, urn), do: urn)

  def comment_on(_echo), do: nil

  # A saved body's keys are strings once it's been read back.
  defp object(record), do: record["object"] || record[:object]

  @impl true
  def delete(%Echo{platform_id: "urn:li:comment:" <> _ = urn, parts: [%{record: record} | _]}) do
    with post_urn when is_binary(post_urn) <- object(record),
         [_, id] <- Regex.run(~r/,(\d+)\)$/, urn),
         {:ok, connection} <- Connections.linkedin_session() do
      connection.credentials["access_token"]
      |> LinkedIn.delete_comment(post_urn, id)
      |> deleted()
    else
      {:error, reason} -> {:error, reason}
      _unknown -> by_hand()
    end
  end

  # A comment whose own URN isn't known: deleting by the post's would
  # take down the post it's on.
  def delete(%Echo{parts: [%{record: record} | _]}) when is_map_key(record, "object"),
    do: by_hand()

  def delete(%Echo{platform_id: "urn:li:" <> _ = urn}) do
    with {:ok, connection} <- Connections.linkedin_session() do
      connection.credentials["access_token"] |> LinkedIn.delete_post(urn) |> deleted()
    end
  end

  def delete(%Echo{parts: [_ | _]}), do: by_hand()

  def delete(%Echo{}), do: :ok

  defp deleted(:ok), do: :ok
  defp deleted({:error, :unauthorized}), do: {:error, :reconnect_needed}

  defp deleted({:error, {:refused, status, body}}),
    do: {:error, {:refused, "LinkedIn refused to delete it (#{status}): #{message(body)}"}}

  defp deleted({:error, reason}),
    do: {:error, "Couldn't delete it from LinkedIn: #{describe(reason)}"}

  defp by_hand,
    do:
      {:error,
       {:refused, "LinkedIn never said which post it is, so it can't be deleted from here"}}

  @doc false
  # A follow-up as LinkedIn's Comments API takes it.
  def comment(thought, post_urn, actor) do
    link_back =
      if thought.images != [],
        do: BrilliantFantasticWeb.Endpoint.url() <> "/thoughts/#{thought.number}"

    %{
      actor: actor,
      object: post_urn,
      message: %{text: Text.LinkedIn.comment(thought.body, link_back)}
    }
  end

  @doc false
  # The post as LinkedIn's Posts API takes it. `content` is the uploaded
  # photos' image URNs, or the card's thumbnail URN (or nil).
  # `follows_url` is the post a follow-up links back to.
  def post(thought, content, author, follows_url \\ nil) do
    card = card(thought)

    %{
      author: author,
      commentary: Text.LinkedIn.commentary(thought.body, card && card.url, follows_url),
      visibility: "PUBLIC",
      distribution: %{
        feedDistribution: "MAIN_FEED",
        targetEntities: [],
        thirdPartyDistributionChannels: []
      },
      lifecycleState: "PUBLISHED",
      isReshareDisabledByAuthor: false
    }
    |> put_content(thought, card, content)
  end

  # Photos win over a link card.
  defp card(%{images: [_ | _]}), do: nil
  defp card(thought), do: thought.link_card

  defp put_content(post, %{images: [image]}, _card, [urn]),
    do: Map.put(post, :content, %{media: photo(image, urn)})

  defp put_content(post, %{images: [_ | _] = images}, _card, urns) do
    photos = Enum.zip_with(images, urns, &photo/2)
    Map.put(post, :content, %{multiImage: %{images: photos}})
  end

  defp put_content(post, _thought, nil, _thumbnail), do: post
  defp put_content(post, _thought, card, thumbnail), do: put_article(post, card, thumbnail)

  defp photo(image, urn), do: %{id: urn, altText: image.alt || ""}

  defp put_article(post, card, thumbnail) do
    article =
      %{
        source: card.url,
        title: if(card.title == "", do: Text.site(card.url), else: card.title),
        description: card.description,
        thumbnail: thumbnail
      }
      |> Map.reject(fn {_key, value} -> value in [nil, ""] end)

    Map.put(post, :content, %{article: article})
  end

  defp save_post(echo, post) do
    case echo |> Echo.changeset(%{parts: [%{record: post}]}) |> Repo.update() do
      {:ok, echo} -> {:ok, echo}
      {:error, changeset} -> {:error, "Couldn't save the post: #{inspect(changeset.errors)}"}
    end
  end

  defp send_post(echo, post, connection) do
    case LinkedIn.create_post(connection.credentials["access_token"], post) do
      {:ok, urn, response} ->
        {:ok,
         %{
           url: "https://www.linkedin.com/feed/update/#{urn}/",
           platform_id: urn,
           response: response
         }}

      error ->
        not_sent(echo, error)
    end
  end

  defp send_comment(echo, post_urn, comment, connection) do
    case LinkedIn.create_comment(connection.credentials["access_token"], post_urn, comment) do
      {:ok, urn, response} ->
        {:ok, %{url: comment_url(post_urn, urn), platform_id: urn, response: response}}

      # Most likely a connection made before commenting was asked for.
      {:error, {:refused, 403, body}} ->
        forget_post(echo)

        {:error,
         {:refused,
          "LinkedIn refused the comment (403): #{message(body)}. " <>
            "Reconnect LinkedIn to allow comments."}}

      error ->
        not_sent(echo, error)
    end
  end

  defp comment_url(post_urn, comment_urn),
    do:
      "https://www.linkedin.com/feed/update/#{post_urn}/?commentUrn=" <>
        URI.encode_www_form(comment_urn)

  defp not_sent(_echo, {:error, {:unclear, reason}}) do
    {:error, {:uncertain, "LinkedIn didn't answer, so it may have posted: #{describe(reason)}"}}
  end

  defp not_sent(echo, {:error, reason}) do
    forget_post(echo)
    not_posted(reason)
  end

  # LinkedIn didn't make the post, so the next attempt can send it.
  defp forget_post(echo), do: echo |> Echo.changeset(%{parts: []}) |> Repo.update!()

  defp not_posted(:unauthorized), do: {:error, :reconnect_needed}

  defp not_posted({:refused, status, body}),
    do: {:error, {:refused, "LinkedIn refused it (#{status}): #{message(body)}"}}

  defp not_posted({:not_created, reason}), do: {:error, describe(reason)}

  ## Photos and the card's image

  defp content(%{images: [_ | _] = images}, connection) do
    Enum.reduce_while(images, {:ok, []}, fn image, {:ok, urns} ->
      case upload_photo(image, connection) do
        {:ok, urn} -> {:cont, {:ok, urns ++ [urn]}}
        error -> {:halt, error}
      end
    end)
  end

  defp content(thought, connection), do: thumbnail(thought.link_card, connection)

  defp upload_photo(image, connection) do
    token = connection.credentials["access_token"]

    with {:ok, jpeg} <- read_photo(image.key),
         {:ok, upload} <-
           step(:photo, LinkedIn.initialize_image_upload(token, connection.account_id)),
         :ok <- step(:photo, LinkedIn.upload_image(token, upload.upload_url, jpeg)) do
      wait_until_available(token, upload.image, @image_checks, :photo)
    end
  end

  # Stored photos are JPEGs already.
  defp read_photo(key) do
    case Media.read(key) do
      {:ok, bytes} -> {:ok, bytes}
      {:error, reason} -> {:error, "Couldn't read a photo: #{inspect(reason)}"}
    end
  end

  defp thumbnail(nil, _connection), do: {:ok, nil}
  defp thumbnail(%{image_key: nil}, _connection), do: {:ok, nil}

  defp thumbnail(%{image_key: key}, connection) do
    token = connection.credentials["access_token"]

    with {:ok, jpeg} <- read_jpeg(key),
         {:ok, upload} <-
           step(:upload, LinkedIn.initialize_image_upload(token, connection.account_id)),
         :ok <- step(:upload, LinkedIn.upload_image(token, upload.upload_url, jpeg)) do
      wait_until_available(token, upload.image, @image_checks, :thumbnail)
    end
  end

  defp read_jpeg(key) do
    with {:ok, bytes} <- Media.read(key),
         {:ok, image} <- Image.from_binary(bytes),
         {:ok, jpeg} <- Image.write(image, :memory, suffix: ".jpg", quality: 85) do
      {:ok, jpeg}
    else
      {:error, reason} -> {:error, "Couldn't read the card's image: #{inspect(reason)}"}
    end
  end

  # A post made before its image is ready isn't shown to anyone, so wait.
  # A card's image LinkedIn couldn't process, or whose status can't be
  # read, leaves the card without one rather than holding the post back.
  # A photo it couldn't process is tried again: the post would be missing
  # it. A photo whose status can't be read goes out, as it most likely is
  # ready.
  defp wait_until_available(token, image, checks_left, kind) do
    case LinkedIn.image_status(token, image) do
      {:ok, "AVAILABLE"} ->
        {:ok, image}

      {:ok, "PROCESSING_FAILED"} when kind == :photo ->
        {:error, "LinkedIn couldn't process a photo"}

      {:ok, "PROCESSING_FAILED"} ->
        Logger.warning("LinkedIn couldn't process the card's image #{image}")
        {:ok, nil}

      {:ok, _waiting} when checks_left > 1 ->
        Process.sleep(image_check_interval())
        wait_until_available(token, image, checks_left - 1, kind)

      {:ok, status} ->
        {:error, "LinkedIn was still processing #{what(kind)} (#{status})"}

      {:error, :unauthorized} ->
        {:error, :reconnect_needed}

      {:error, reason} ->
        Logger.warning("Couldn't check #{what(kind)} #{image}: #{describe(reason)}")
        if kind == :photo, do: {:ok, image}, else: {:ok, nil}
    end
  end

  defp what(:photo), do: "a photo"
  defp what(:thumbnail), do: "the card's image"

  defp step(_step, {:error, :unauthorized}), do: {:error, :reconnect_needed}

  defp step(:upload, {:error, reason}),
    do: {:error, "Couldn't upload the card's image: #{describe(reason)}"}

  defp step(:photo, {:error, reason}),
    do: {:error, "Couldn't upload a photo: #{describe(reason)}"}

  defp step(_step, result), do: result

  defp image_check_interval,
    do: Application.get_env(:bf, :linkedin_image_check_interval, @image_check_interval)

  defp describe({:http, status, body}), do: "LinkedIn answered #{status}: #{message(body)}"

  defp describe(%{__exception__: true} = exception),
    do: "Couldn't reach LinkedIn: #{Exception.message(exception)}"

  defp describe(reason) when is_binary(reason), do: reason

  defp message(%{"message" => message}) when is_binary(message), do: message
  defp message(body) when is_binary(body) and body != "", do: body
  defp message(body), do: inspect(body)
end
