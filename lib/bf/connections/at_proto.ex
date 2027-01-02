defmodule BrilliantFantastic.Connections.AtProto do
  @moduledoc """
  The AT Protocol, which Bluesky runs on, over Req: sessions, and writing,
  reading and uploading records. Its calls are the protocol's own
  (`com.atproto.*`); what a Bluesky post holds is Bluesky's
  (`app.bsky.*`, see `BrilliantFantastic.Thoughts.Publishers.Bluesky`).

  Terms:

    * **DID** (decentralized identifier): an account's permanent ID, such
      as `did:plc:vhjaqiiwhlmort5wbgl2qvcj`. A handle like `bf.lol` can
      change; the DID doesn't, so records are stored under it.
    * **PDS** (personal data server): the server that holds an account's
      records, saved with the session as `"service"`.
    * **Record key**: a record's name within its collection. Posts use
      timestamp IDs (`BrilliantFantastic.Connections.AtProto.TimestampId`).
    * **CID** (content ID): a hash of a record's contents
      (`BrilliantFantastic.Connections.AtProto.ContentId`).

  Signing in with the app password (`createSession`) is limited to 300 a
  day, so the session is saved and renewed with `refreshSession` instead.

  Writes go to the account's own PDS, the `"service"` saved with the
  session. Req doesn't retry them: a POST that may have gone through is
  the caller's to check (see `BrilliantFantastic.Thoughts.Publishers.Bluesky`).
  """

  @type session :: %{
          required(String.t()) => String.t()
        }

  @doc """
  Signs in with a handle and app password. Returns the session as it is
  saved: `"did"`, `"handle"`, `"service"` (the account's PDS),
  `"access_jwt"` and `"refresh_jwt"`.
  """
  @spec create_session(String.t(), String.t(), String.t()) ::
          {:ok, session()} | {:error, :unauthorized | term()}
  def create_session(service, identifier, password) do
    req(service)
    |> Req.post(
      url: "/xrpc/com.atproto.server.createSession",
      json: %{identifier: identifier, password: password}
    )
    |> handle_session(fallback_service: service)
  end

  @doc "Renews a session with its refresh token."
  @spec refresh_session(String.t(), String.t()) ::
          {:ok, session()} | {:error, :unauthorized | term()}
  def refresh_session(service, refresh_jwt) do
    req(service)
    |> Req.post(
      url: "/xrpc/com.atproto.server.refreshSession",
      auth: {:bearer, refresh_jwt}
    )
    |> handle_session(fallback_service: service)
  end

  @doc """
  Ends a session, so its refresh token stops working. Signed with the
  refresh token, as Bluesky requires.
  """
  @spec delete_session(String.t(), String.t()) :: :ok | {:error, term()}
  def delete_session(service, refresh_jwt) do
    case req(service)
         |> Req.post(url: "/xrpc/com.atproto.server.deleteSession", auth: {:bearer, refresh_jwt}) do
      {:ok, %Req.Response{status: 200}} -> :ok
      # Already expired or ended: nothing left to revoke.
      {:ok, %Req.Response{status: status}} when status in [400, 401] -> :ok
      {:ok, %Req.Response{status: status, body: body}} -> {:error, {:http, status, body}}
      {:error, exception} -> {:error, exception}
    end
  end

  @doc """
  When an access or refresh token expires, read from its `exp` claim.
  Returns `nil` if the token can't be read.
  """
  @spec expires_at(String.t()) :: DateTime.t() | nil
  def expires_at(jwt) do
    with [_header, payload, _signature] <- String.split(jwt, "."),
         {:ok, json} <- Base.url_decode64(payload, padding: false),
         {:ok, %{"exp" => exp}} when is_integer(exp) <- Jason.decode(json),
         {:ok, datetime} <- DateTime.from_unix(exp) do
      datetime
    else
      _ -> nil
    end
  end

  @doc """
  Writes records in one transaction: all of them or none. `writes` are
  `com.atproto.repo.applyWrites#create` maps.

  Errors:

    * `{:refused, body}`: Bluesky turned the request down (a 400); sending
      it again won't help
    * `:expired_token`: the access token has to be renewed first
    * `:rate_limited`: too many writes for now
    * anything else: the writes may or may not have been made
  """
  @spec apply_writes(String.t(), String.t(), String.t(), [map()]) ::
          {:ok, map()} | {:error, term()}
  def apply_writes(service, access_jwt, repo, writes) do
    req(service)
    |> Req.post(
      url: "/xrpc/com.atproto.repo.applyWrites",
      auth: {:bearer, access_jwt},
      json: %{repo: repo, validate: true, writes: writes},
      retry: false
    )
    |> handle_write()
  end

  @doc """
  Deletes a record. Deleting one that isn't there succeeds too, so it's
  safe to try again. Errors are those of `apply_writes/4`.
  """
  @spec delete_record(String.t(), String.t(), String.t(), String.t(), String.t()) ::
          :ok | {:error, term()}
  def delete_record(service, access_jwt, repo, collection, rkey) do
    req(service)
    |> Req.post(
      url: "/xrpc/com.atproto.repo.deleteRecord",
      auth: {:bearer, access_jwt},
      json: %{repo: repo, collection: collection, rkey: rkey}
    )
    |> handle_write()
    |> case do
      {:ok, _body} -> :ok
      error -> error
    end
  end

  @doc "A record, or `{:error, :not_found}` if there's no such record."
  @spec get_record(String.t(), String.t(), String.t(), String.t()) ::
          {:ok, map()} | {:error, :not_found | term()}
  def get_record(service, repo, collection, rkey) do
    case req(service)
         |> Req.get(
           url: "/xrpc/com.atproto.repo.getRecord",
           params: [repo: repo, collection: collection, rkey: rkey]
         ) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %Req.Response{status: 400, body: %{"error" => "RecordNotFound"}}} ->
        {:error, :not_found}

      {:ok, %Req.Response{status: status, body: body}} ->
        {:error, {:http, status, body}}

      {:error, exception} ->
        {:error, exception}
    end
  end

  @doc """
  An account's Bluesky profile, such as `"displayName"` and `"avatar"` (a
  URL), asked of the signed-in account's PDS, which passes it on to
  Bluesky.
  """
  @spec get_profile(String.t(), String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_profile(service, access_jwt, actor) do
    case req(service)
         |> Req.get(
           url: "/xrpc/app.bsky.actor.getProfile",
           auth: {:bearer, access_jwt},
           params: [actor: actor]
         ) do
      {:ok, %Req.Response{status: 200, body: %{} = body}} -> {:ok, body}
      {:ok, %Req.Response{status: status, body: body}} -> {:error, {:http, status, body}}
      {:error, exception} -> {:error, exception}
    end
  end

  @doc """
  A post and the replies under it, `depth` levels down, as Bluesky shows
  them (`app.bsky.feed.getPostThread`): the `"thread"` of the answer. Asks
  no sign-in of the public AppView. `{:error, :not_found}` when there's
  no such post.
  """
  @spec get_post_thread(String.t(), String.t(), pos_integer()) ::
          {:ok, map()} | {:error, :not_found | term()}
  def get_post_thread(service, uri, depth) do
    case req(service)
         |> Req.get(
           url: "/xrpc/app.bsky.feed.getPostThread",
           params: [uri: uri, depth: depth, parentHeight: 0]
         ) do
      {:ok, %Req.Response{status: 200, body: %{"thread" => thread}}} -> {:ok, thread}
      {:ok, %Req.Response{status: 400, body: %{"error" => "NotFound"}}} -> {:error, :not_found}
      {:ok, %Req.Response{status: status, body: body}} -> {:error, {:http, status, body}}
      {:error, exception} -> {:error, exception}
    end
  end

  @doc """
  An account's newest posts and their own threads, newest first, as
  Bluesky shows them (`app.bsky.feed.getAuthorFeed` with
  `posts_and_author_threads`): the `"feed"` of the answer. Each item has
  a `"post"`, and a `"reason"` when it's a repost. Asks no sign-in of the
  public AppView.
  """
  @spec get_author_feed(String.t(), String.t(), pos_integer()) ::
          {:ok, [map()]} | {:error, term()}
  def get_author_feed(service, actor, limit) do
    case req(service)
         |> Req.get(
           url: "/xrpc/app.bsky.feed.getAuthorFeed",
           params: [actor: actor, filter: "posts_and_author_threads", limit: limit]
         ) do
      {:ok, %Req.Response{status: 200, body: %{"feed" => feed}}} when is_list(feed) -> {:ok, feed}
      {:ok, %Req.Response{status: status, body: body}} -> {:error, {:http, status, body}}
      {:error, exception} -> {:error, exception}
    end
  end

  @doc """
  A blob's bytes, such as a post's video, from the PDS that holds the
  account's records.
  """
  @spec get_blob(String.t(), String.t(), String.t()) :: {:ok, binary()} | {:error, term()}
  def get_blob(service, did, cid) do
    case req(service)
         |> Req.get(
           url: "/xrpc/com.atproto.sync.getBlob",
           params: [did: did, cid: cid],
           decode_body: false
         ) do
      {:ok, %Req.Response{status: 200, body: bytes}} -> {:ok, bytes}
      {:ok, %Req.Response{status: status, body: body}} -> {:error, {:http, status, body}}
      {:error, exception} -> {:error, exception}
    end
  end

  @doc "The DID a handle belongs to, or `{:error, :not_found}`."
  @spec resolve_handle(String.t(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def resolve_handle(service, handle) do
    case req(service)
         |> Req.get(url: "/xrpc/com.atproto.identity.resolveHandle", params: [handle: handle]) do
      {:ok, %Req.Response{status: 200, body: %{"did" => did}}} -> {:ok, did}
      {:ok, %Req.Response{status: 400}} -> {:error, :not_found}
      {:ok, %Req.Response{status: status, body: body}} -> {:error, {:http, status, body}}
      {:error, exception} -> {:error, exception}
    end
  end

  @doc """
  Uploads an image for a post to use, returning its blob: a map with
  `"$type" => "blob"`, its `"ref"`, `"mimeType"` and `"size"`. Bluesky
  drops a blob that no record uses within about an hour; uploading the
  same bytes again gives the same blob.
  """
  @spec upload_blob(String.t(), String.t(), binary(), String.t()) ::
          {:ok, map()} | {:error, term()}
  def upload_blob(service, access_jwt, bytes, mime_type) do
    case req(service)
         |> Req.post(
           url: "/xrpc/com.atproto.repo.uploadBlob",
           auth: {:bearer, access_jwt},
           headers: [content_type: mime_type],
           body: bytes
         ) do
      {:ok, %Req.Response{status: 200, body: %{"blob" => blob}}} -> {:ok, blob}
      {:ok, %Req.Response{status: status, body: body}} -> {:error, {:http, status, body}}
      {:error, exception} -> {:error, exception}
    end
  end

  defp handle_write({:ok, %Req.Response{status: 200, body: body}}), do: {:ok, body}

  defp handle_write({:ok, %Req.Response{status: status, body: %{"error" => error}}})
       when status in [400, 401] and error in ["ExpiredToken", "InvalidToken"],
       do: {:error, :expired_token}

  defp handle_write({:ok, %Req.Response{status: 400, body: body}}), do: {:error, {:refused, body}}
  defp handle_write({:ok, %Req.Response{status: 429}}), do: {:error, :rate_limited}

  defp handle_write({:ok, %Req.Response{status: status, body: body}}),
    do: {:error, {:http, status, body}}

  defp handle_write({:error, exception}), do: {:error, exception}

  # The session as it's saved. Its "service" is the account's own PDS,
  # from its DID document, or the one asked when that doesn't name one.
  defp handle_session({:ok, %Req.Response{status: 200, body: body}}, fallback_service: service) do
    {:ok,
     %{
       "did" => body["did"],
       "handle" => body["handle"],
       "service" => pds(body["didDoc"]) || service,
       "access_jwt" => body["accessJwt"],
       "refresh_jwt" => body["refreshJwt"]
     }}
  end

  # A wrong app password, or an expired or revoked refresh token.
  defp handle_session({:ok, %Req.Response{status: status}}, _opts) when status in [400, 401],
    do: {:error, :unauthorized}

  defp handle_session({:ok, %Req.Response{status: status, body: body}}, _opts),
    do: {:error, {:http, status, body}}

  defp handle_session({:error, exception}, _opts), do: {:error, exception}

  # The account's own PDS, from its DID document, so later calls go
  # straight there rather than through bsky.social.
  defp pds(%{"service" => services}) when is_list(services) do
    Enum.find_value(services, fn
      %{"id" => "#atproto_pds", "serviceEndpoint" => endpoint} -> endpoint
      _ -> nil
    end)
  end

  defp pds(_did_doc), do: nil

  defp req(service) do
    Req.new(base_url: service, retry: :transient)
    |> Req.merge(Application.get_env(:bf, :at_proto_req_options, []))
  end
end
