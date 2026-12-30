defmodule BrilliantFantastic.Connections.LinkedIn do
  @moduledoc """
  LinkedIn's 3-legged OAuth flow, `/userinfo`, and creating and deleting
  posts, the images they show, and comments, over Req. Commenting needs
  `w_member_social_feed`; a connection made before it was asked for has
  to be made again.

  Self-serve apps get no refresh token: an access token lasts 60 days, then
  an admin signs in again.

  Posts and images use LinkedIn's versioned REST API. Each version is
  supported for at least a year after it's published, so `@version` has
  to move forward before then: 202611 is supported until at least
  November 2027.
  """

  @authorize_url "https://www.linkedin.com/oauth/v2/authorization"
  @token_url "https://www.linkedin.com/oauth/v2/accessToken"
  @userinfo_url "https://api.linkedin.com/v2/userinfo"
  @scope "openid profile w_member_social"
  # Commenting needs this too, which only comes with LinkedIn's Community
  # Management API.
  @comment_scope "w_member_social_feed"
  @rest_url "https://api.linkedin.com/rest"
  @version "202611"
  # A post that takes longer than this may or may not have been made.
  @post_timeout 60_000

  @doc """
  The LinkedIn page that asks an admin to allow the app. With
  `comments: true` it asks to comment too.
  """
  @spec authorize_url(String.t(), String.t(), String.t(), keyword()) :: String.t()
  def authorize_url(client_id, redirect_uri, state, opts \\ []) do
    scope = if opts[:comments], do: @scope <> " " <> @comment_scope, else: @scope

    query =
      URI.encode_query(
        response_type: "code",
        client_id: client_id,
        redirect_uri: redirect_uri,
        state: state,
        scope: scope
      )

    @authorize_url <> "?" <> query
  end

  @doc "Whether the scope a token was granted lets it comment."
  @spec comments?(String.t() | nil) :: boolean()
  def comments?(scope) when is_binary(scope),
    do: @comment_scope in String.split(scope, [" ", ","], trim: true)

  def comments?(_scope), do: false

  @doc """
  Trades the code from the callback for an access token. Returns
  `"access_token"`, `"expires_in"` (seconds) and `"scope"`, what was
  granted.
  """
  @spec exchange_code(String.t(), String.t(), String.t(), String.t()) ::
          {:ok, map()} | {:error, term()}
  def exchange_code(code, redirect_uri, client_id, client_secret) do
    req()
    |> Req.post(
      url: @token_url,
      form: [
        grant_type: "authorization_code",
        code: code,
        redirect_uri: redirect_uri,
        client_id: client_id,
        client_secret: client_secret
      ]
    )
    |> handle()
  end

  @doc ~s|The signed-in member: `"sub"` (their member ID), `"name"` and `"picture"` (a URL).|
  @spec userinfo(String.t()) :: {:ok, map()} | {:error, term()}
  def userinfo(access_token) do
    req()
    |> Req.get(url: @userinfo_url, auth: {:bearer, access_token})
    |> handle()
  end

  @doc """
  Creates a post. `post` is the body LinkedIn's Posts API takes. Returns
  the post's URN, from the `x-restli-id` header, and the response.

  Req doesn't retry it, and it waits up to 60 seconds: a post that may
  have been made is the caller's to deal with (see
  `BrilliantFantastic.Thoughts.Publishers.LinkedIn`).

  Errors:

    * `:unauthorized`: the token has expired or been revoked
    * `{:refused, status, body}`: LinkedIn turned the post down (a 4xx
      other than 401 and 429); sending it again won't help
    * `{:not_created, reason}`: LinkedIn answered that it couldn't make
      the post now (a 429 or a 5xx), or it was never reached
    * `{:unclear, reason}`: no answer came, so the post may or may not
      have been made
  """
  @spec create_post(String.t(), map()) :: {:ok, String.t(), map()} | {:error, term()}
  def create_post(access_token, post) do
    rest_req(access_token)
    |> Req.post(url: "/posts", json: post, retry: false, receive_timeout: @post_timeout)
    |> handle_post()
  end

  @doc """
  Deletes a post by its URN. LinkedIn answers the same for a post that's
  already gone, so it's safe to try again.

  Errors:

    * `:unauthorized`: the token has expired or been revoked
    * `{:refused, status, body}`: LinkedIn turned it down (a 4xx other
      than 401, 404 and 429); trying again won't help
    * anything else: it may work if tried again
  """
  @spec delete_post(String.t(), String.t()) :: :ok | {:error, term()}
  def delete_post(access_token, urn) do
    rest_req(access_token)
    |> Req.delete(
      url: "/posts/" <> URI.encode_www_form(urn),
      headers: [x_restli_method: "DELETE"]
    )
    |> handle_delete()
  end

  # A post or comment that's already gone answers 404 or 410.
  defp handle_delete({:ok, %Req.Response{status: status}}) when status in [200, 204, 404, 410],
    do: :ok

  defp handle_delete({:ok, %Req.Response{status: 401}}), do: {:error, :unauthorized}

  defp handle_delete({:ok, %Req.Response{status: status, body: body}})
       when status in 400..499 and status != 429,
       do: {:error, {:refused, status, body}}

  defp handle_delete(other), do: handle_other(other)

  @doc """
  Comments on a post. `post_urn` is the post's share or ugcPost URN, and
  `comment` the body LinkedIn's Comments API takes. Returns the comment's
  URN and the response.

  It's sent like `create_post/2`, with the same errors.
  """
  @spec create_comment(String.t(), String.t(), map()) ::
          {:ok, String.t(), map()} | {:error, term()}
  def create_comment(access_token, post_urn, comment) do
    rest_req(access_token)
    |> Req.post(
      url: comments_path(post_urn),
      json: comment,
      retry: false,
      receive_timeout: @post_timeout
    )
    |> handle_comment(post_urn)
  end

  @doc """
  Deletes a comment by its post's URN and its own ID. Errors as
  `delete_post/2`'s.
  """
  @spec delete_comment(String.t(), String.t(), String.t()) :: :ok | {:error, term()}
  def delete_comment(access_token, post_urn, comment_id) do
    rest_req(access_token)
    |> Req.delete(url: comments_path(post_urn) <> "/" <> comment_id)
    |> handle_delete()
  end

  defp comments_path(post_urn),
    do: "/socialActions/" <> URI.encode_www_form(post_urn) <> "/comments"

  @doc """
  Starts uploading an image for `owner` (a person URN). Returns the URL to
  upload its bytes to and the image's URN.
  """
  @spec initialize_image_upload(String.t(), String.t()) ::
          {:ok, %{upload_url: String.t(), image: String.t()}} | {:error, term()}
  def initialize_image_upload(access_token, owner) do
    case rest_req(access_token)
         |> Req.post(
           url: "/images",
           params: [action: "initializeUpload"],
           json: %{initializeUploadRequest: %{owner: owner}}
         ) do
      {:ok, %Req.Response{status: 200, body: %{"value" => %{"uploadUrl" => url, "image" => urn}}}} ->
        {:ok, %{upload_url: url, image: urn}}

      other ->
        handle_other(other)
    end
  end

  @doc "Uploads an image's bytes to the URL `initialize_image_upload/2` gave."
  @spec upload_image(String.t(), String.t(), binary()) :: :ok | {:error, term()}
  def upload_image(access_token, upload_url, bytes) do
    case req()
         |> Req.put(url: upload_url, auth: {:bearer, access_token}, body: bytes) do
      {:ok, %Req.Response{status: status}} when status in 200..299 -> :ok
      other -> handle_other(other)
    end
  end

  @doc """
  An uploaded image's status: `"WAITING_UPLOAD"`, `"PROCESSING"`,
  `"AVAILABLE"` or `"PROCESSING_FAILED"`. A post can only show it once
  it's `"AVAILABLE"`.
  """
  @spec image_status(String.t(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def image_status(access_token, image_urn) do
    case rest_req(access_token) |> Req.get(url: "/images/" <> URI.encode_www_form(image_urn)) do
      {:ok, %Req.Response{status: 200, body: %{"status" => status}}} -> {:ok, status}
      other -> handle_other(other)
    end
  end

  # LinkedIn names a new comment in its body, as `commentUrn`, and gives
  # its bare ID in the header.
  defp handle_comment({:ok, %Req.Response{status: 201} = response}, post_urn) do
    body = if is_map(response.body), do: response.body, else: %{}
    id = body["id"] || List.first(Req.Response.get_header(response, "x-restli-id"))

    case {body["commentUrn"], id} do
      {urn, _id} when is_binary(urn) ->
        {:ok, urn, %{"status" => 201, "commentUrn" => urn}}

      {nil, id} when is_binary(id) ->
        urn = "urn:li:comment:(#{post_urn},#{id})"
        {:ok, urn, %{"status" => 201, "x-restli-id" => id}}

      _neither ->
        {:error, {:unclear, "LinkedIn said it commented, but didn't name the comment"}}
    end
  end

  defp handle_comment(other, _post_urn), do: handle_post(other)

  defp handle_post({:ok, %Req.Response{status: 201} = response}) do
    case Req.Response.get_header(response, "x-restli-id") do
      [urn | _] -> {:ok, urn, %{"status" => 201, "x-restli-id" => urn}}
      [] -> {:error, {:unclear, "LinkedIn said it posted, but didn't name the post"}}
    end
  end

  defp handle_post({:ok, %Req.Response{status: 401}}), do: {:error, :unauthorized}

  defp handle_post({:ok, %Req.Response{status: status, body: body}})
       when status == 429 or status >= 500,
       do: {:error, {:not_created, {:http, status, body}}}

  defp handle_post({:ok, %Req.Response{status: status, body: body}}),
    do: {:error, {:refused, status, body}}

  # The request never left: nothing was posted.
  defp handle_post({:error, %Req.TransportError{reason: reason} = exception})
       when reason in [:econnrefused, :nxdomain, :ehostunreach, :enetunreach],
       do: {:error, {:not_created, exception}}

  defp handle_post({:error, exception}), do: {:error, {:unclear, exception}}

  defp handle_other({:ok, %Req.Response{status: 401}}), do: {:error, :unauthorized}

  defp handle_other({:ok, %Req.Response{status: status, body: body}}),
    do: {:error, {:http, status, body}}

  defp handle_other({:error, exception}), do: {:error, exception}

  defp handle({:ok, %Req.Response{status: 200, body: body}}) when is_map(body), do: {:ok, body}

  defp handle({:ok, %Req.Response{status: status, body: body}}),
    do: {:error, {:http, status, body}}

  defp handle({:error, exception}), do: {:error, exception}

  defp rest_req(access_token) do
    req()
    |> Req.merge(
      base_url: @rest_url,
      auth: {:bearer, access_token},
      headers: [linkedin_version: @version, x_restli_protocol_version: "2.0.0"]
    )
  end

  defp req do
    Req.new(retry: :transient)
    |> Req.merge(Application.get_env(:bf, :linkedin_req_options, []))
  end
end
