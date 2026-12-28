defmodule BrilliantFantasticWeb.Connections.LinkedInControllerTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  alias BrilliantFantastic.Connections
  alias BrilliantFantastic.Connections.LinkedIn

  test "requires sign-in", %{conn: conn} do
    conn = get(conn, ~p"/admin/connections/linkedin")
    assert redirected_to(conn) == ~p"/admin/login"
  end

  describe "signed in" do
    setup :register_and_log_in_user

    test "sends the admin to LinkedIn with a state kept in the session", %{conn: conn} do
      conn = get(conn, ~p"/admin/connections/linkedin")

      %URI{host: "www.linkedin.com", query: query} = URI.parse(redirected_to(conn))
      params = URI.decode_query(query)

      assert params["state"] == get_session(conn, :linkedin_oauth_state)
      assert params["redirect_uri"] == url(~p"/admin/connections/linkedin/callback")
    end

    test "saves the connection when the state matches", %{conn: conn} do
      Req.Test.stub(LinkedIn, fn conn ->
        case conn.request_path do
          "/oauth/v2/accessToken" ->
            Req.Test.json(conn, %{"access_token" => "linkedin-token", "expires_in" => 5_184_000})

          "/v2/userinfo" ->
            Req.Test.json(conn, %{"sub" => "abc123", "name" => "Jamie Wright"})
        end
      end)

      conn = get(conn, ~p"/admin/connections/linkedin")
      state = get_session(conn, :linkedin_oauth_state)

      conn = get(conn, ~p"/admin/connections/linkedin/callback?code=the-code&state=#{state}")

      assert redirected_to(conn) == ~p"/admin/connections"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "LinkedIn connected"
      assert get_session(conn, :linkedin_oauth_state) == nil
      assert Connections.get_connection(:linkedin).account_id == "urn:li:person:abc123"
    end

    test "refuses a callback whose state doesn't match", %{conn: conn} do
      Req.Test.stub(LinkedIn, fn _conn -> flunk("no request expected") end)
      conn = get(conn, ~p"/admin/connections/linkedin")

      conn = get(conn, ~p"/admin/connections/linkedin/callback?code=the-code&state=forged")

      assert redirected_to(conn) == ~p"/admin/connections"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "didn't match"
      assert Connections.get_connection(:linkedin) == nil
    end

    test "passes on LinkedIn's reason when the admin cancels", %{conn: conn} do
      conn =
        get(
          conn,
          ~p"/admin/connections/linkedin/callback?error=user_cancelled_login&error_description=The+member+cancelled"
        )

      assert redirected_to(conn) == ~p"/admin/connections"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) == "The member cancelled"
    end
  end
end
