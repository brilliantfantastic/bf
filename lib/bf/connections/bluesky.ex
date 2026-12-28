defmodule BrilliantFantastic.Connections.Bluesky do
  @moduledoc """
  Bluesky's session endpoints, over Req.

  Signing in with the app password (`createSession`) is limited to 300 a
  day, so the session is saved and renewed with `refreshSession` instead.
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
    |> handle(service)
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
    |> handle(service)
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

  defp handle({:ok, %Req.Response{status: 200, body: body}}, service) do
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
  defp handle({:ok, %Req.Response{status: status}}, _service) when status in [400, 401],
    do: {:error, :unauthorized}

  defp handle({:ok, %Req.Response{status: status, body: body}}, _service),
    do: {:error, {:http, status, body}}

  defp handle({:error, exception}, _service), do: {:error, exception}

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
    |> Req.merge(Application.get_env(:bf, :bluesky_req_options, []))
  end
end
