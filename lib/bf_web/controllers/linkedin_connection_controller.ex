defmodule BrilliantFantasticWeb.LinkedInConnectionController do
  @moduledoc """
  LinkedIn's OAuth redirect and callback, for /admin/connections. A random
  `state` kept in the session ties the callback to the sign-in that started
  it.
  """
  use BrilliantFantasticWeb, :controller

  require Logger

  alias BrilliantFantastic.Connections

  @state_key :linkedin_oauth_state

  def new(conn, _params) do
    if Connections.configured?(:linkedin) do
      state = 32 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

      conn
      |> put_session(@state_key, state)
      |> redirect(external: Connections.linkedin_authorize_url(redirect_uri(), state))
    else
      conn
      |> put_flash(:error, "Set LINKEDIN_CLIENT_ID and LINKEDIN_CLIENT_SECRET first.")
      |> redirect(to: ~p"/admin/connections")
    end
  end

  def create(conn, %{"code" => code, "state" => state}) do
    expected = get_session(conn, @state_key)
    conn = delete_session(conn, @state_key)

    with true <- is_binary(expected) and Plug.Crypto.secure_compare(state, expected),
         {:ok, _connection} <- Connections.connect_linkedin(code, redirect_uri()) do
      back(conn, :info, "LinkedIn connected.")
    else
      false ->
        back(conn, :error, "That LinkedIn sign-in didn't match. Try connecting again.")

      {:error, reason} ->
        Logger.warning("LinkedIn connection failed: #{inspect(reason)}")
        back(conn, :error, "LinkedIn didn't connect. Try again.")
    end
  end

  # Jamie cancelled, or LinkedIn refused, on its own page.
  def create(conn, params) do
    message = params["error_description"] || "LinkedIn didn't connect."

    conn
    |> delete_session(@state_key)
    |> back(:error, message)
  end

  defp back(conn, kind, message) do
    conn
    |> put_flash(kind, message)
    |> redirect(to: ~p"/admin/connections")
  end

  # Must match a redirect URL registered on the LinkedIn app.
  defp redirect_uri, do: url(~p"/admin/connections/linkedin/callback")
end
