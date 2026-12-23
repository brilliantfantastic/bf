defmodule BrilliantFantasticWeb.UserSessionControllerTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  import BrilliantFantastic.AccountsFixtures

  setup do
    %{user: user_fixture()}
  end

  describe "POST /admin/sign-in" do
    test "signs in with a valid magic link token", %{conn: conn, user: user} do
      {token, _hashed_token} = generate_user_magic_link_token(user)

      conn = post(conn, ~p"/admin/sign-in", %{"user" => %{"token" => token}})

      assert get_session(conn, :user_token)
      assert conn.resp_cookies["_brilliant_fantastic_web_user_remember_me"]
      assert redirected_to(conn) == ~p"/admin/thoughts"
    end

    test "rejects an invalid token", %{conn: conn} do
      conn = post(conn, ~p"/admin/sign-in", %{"user" => %{"token" => "invalid"}})

      refute get_session(conn, :user_token)
      assert redirected_to(conn) == ~p"/admin/sign-in"
    end
  end

  describe "DELETE /admin/sign-out" do
    test "signs the user out", %{conn: conn, user: user} do
      conn = conn |> log_in_user(user) |> delete(~p"/admin/sign-out")

      assert redirected_to(conn) == ~p"/"
      refute get_session(conn, :user_token)
    end

    test "succeeds even if the user is not signed in", %{conn: conn} do
      conn = delete(conn, ~p"/admin/sign-out")

      assert redirected_to(conn) == ~p"/"
      refute get_session(conn, :user_token)
    end
  end
end
