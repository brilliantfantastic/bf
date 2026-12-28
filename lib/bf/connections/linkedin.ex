defmodule BrilliantFantastic.Connections.LinkedIn do
  @moduledoc """
  LinkedIn's 3-legged OAuth flow and `/userinfo`, over Req.

  Self-serve apps get no refresh token: an access token lasts 60 days, then
  an admin signs in again.
  """

  @authorize_url "https://www.linkedin.com/oauth/v2/authorization"
  @token_url "https://www.linkedin.com/oauth/v2/accessToken"
  @userinfo_url "https://api.linkedin.com/v2/userinfo"
  @scope "openid profile w_member_social"

  @doc "The LinkedIn page that asks an admin to allow the app."
  @spec authorize_url(String.t(), String.t(), String.t()) :: String.t()
  def authorize_url(client_id, redirect_uri, state) do
    query =
      URI.encode_query(
        response_type: "code",
        client_id: client_id,
        redirect_uri: redirect_uri,
        state: state,
        scope: @scope
      )

    @authorize_url <> "?" <> query
  end

  @doc """
  Trades the code from the callback for an access token. Returns
  `"access_token"` and `"expires_in"` (seconds).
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

  @doc ~s|The signed-in member: `"sub"` (their member ID) and `"name"`.|
  @spec userinfo(String.t()) :: {:ok, map()} | {:error, term()}
  def userinfo(access_token) do
    req()
    |> Req.get(url: @userinfo_url, auth: {:bearer, access_token})
    |> handle()
  end

  defp handle({:ok, %Req.Response{status: 200, body: body}}) when is_map(body), do: {:ok, body}

  defp handle({:ok, %Req.Response{status: status, body: body}}),
    do: {:error, {:http, status, body}}

  defp handle({:error, exception}), do: {:error, exception}

  defp req do
    Req.new(retry: :transient)
    |> Req.merge(Application.get_env(:bf, :linkedin_req_options, []))
  end
end
