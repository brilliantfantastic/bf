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
  `Text.LinkedIn.commentary/2`). A link card becomes an article, its image
  converted to JPEG (LinkedIn doesn't take WebP) and uploaded as the
  thumbnail.

  Deleting an Echo deletes its post by the URN saved in `platform_id`.
  One with no URN but a saved post may be on LinkedIn under a name we
  don't know, so an admin removes it by hand; one with neither was never
  sent.
  """
  @behaviour BrilliantFantastic.Thoughts.Publisher

  require Logger

  alias BrilliantFantastic.{Connections, Media, Repo}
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
    with {:ok, connection} <- Connections.linkedin_session(),
         {:ok, thumbnail} <- thumbnail(echo.thought.link_card, connection),
         post = post(echo.thought, thumbnail, connection.account_id),
         {:ok, echo} <- save_post(echo, post) do
      send_post(echo, post, connection)
    end
  end

  @impl true
  def delete(%Echo{platform_id: "urn:li:" <> _ = urn}) do
    with {:ok, connection} <- Connections.linkedin_session() do
      case LinkedIn.delete_post(connection.credentials["access_token"], urn) do
        :ok ->
          :ok

        {:error, :unauthorized} ->
          {:error, :reconnect_needed}

        {:error, {:refused, status, body}} ->
          {:error, {:refused, "LinkedIn refused to delete it (#{status}): #{message(body)}"}}

        {:error, reason} ->
          {:error, "Couldn't delete it from LinkedIn: #{describe(reason)}"}
      end
    end
  end

  def delete(%Echo{parts: [_ | _]}) do
    {:error, {:refused, "LinkedIn never said which post it is, so it can't be deleted from here"}}
  end

  def delete(%Echo{}), do: :ok

  @doc false
  # The post as LinkedIn's Posts API takes it.
  def post(thought, thumbnail, author) do
    card = thought.link_card

    %{
      author: author,
      commentary: Text.LinkedIn.commentary(thought.body, card && card.url),
      visibility: "PUBLIC",
      distribution: %{
        feedDistribution: "MAIN_FEED",
        targetEntities: [],
        thirdPartyDistributionChannels: []
      },
      lifecycleState: "PUBLISHED",
      isReshareDisabledByAuthor: false
    }
    |> put_article(card, thumbnail)
  end

  defp put_article(post, nil, _thumbnail), do: post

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

      {:error, {:unclear, reason}} ->
        {:error,
         {:uncertain, "LinkedIn didn't answer, so it may have posted: #{describe(reason)}"}}

      {:error, reason} ->
        forget_post(echo)
        not_posted(reason)
    end
  end

  # LinkedIn didn't make the post, so the next attempt can send it.
  defp forget_post(echo), do: echo |> Echo.changeset(%{parts: []}) |> Repo.update!()

  defp not_posted(:unauthorized), do: {:error, :reconnect_needed}

  defp not_posted({:refused, status, body}),
    do: {:error, {:refused, "LinkedIn refused it (#{status}): #{message(body)}"}}

  defp not_posted({:not_created, reason}), do: {:error, describe(reason)}

  ## The card's image

  defp thumbnail(nil, _connection), do: {:ok, nil}
  defp thumbnail(%{image_key: nil}, _connection), do: {:ok, nil}

  defp thumbnail(%{image_key: key}, connection) do
    token = connection.credentials["access_token"]

    with {:ok, jpeg} <- read_jpeg(key),
         {:ok, upload} <-
           step(:upload, LinkedIn.initialize_image_upload(token, connection.account_id)),
         :ok <- step(:upload, LinkedIn.upload_image(token, upload.upload_url, jpeg)) do
      wait_until_available(token, upload.image, @image_checks)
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
  # An image LinkedIn couldn't process, or whose status can't be read,
  # leaves the card without one rather than holding the post back.
  defp wait_until_available(token, image, checks_left) do
    case LinkedIn.image_status(token, image) do
      {:ok, "AVAILABLE"} ->
        {:ok, image}

      {:ok, "PROCESSING_FAILED"} ->
        Logger.warning("LinkedIn couldn't process the card's image #{image}")
        {:ok, nil}

      {:ok, _waiting} when checks_left > 1 ->
        Process.sleep(image_check_interval())
        wait_until_available(token, image, checks_left - 1)

      {:ok, status} ->
        {:error, "LinkedIn was still processing the card's image (#{status})"}

      {:error, :unauthorized} ->
        {:error, :reconnect_needed}

      {:error, reason} ->
        Logger.warning("Couldn't check the card's image #{image}: #{describe(reason)}")
        {:ok, nil}
    end
  end

  defp step(_step, {:error, :unauthorized}), do: {:error, :reconnect_needed}

  defp step(:upload, {:error, reason}),
    do: {:error, "Couldn't upload the card's image: #{describe(reason)}"}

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
