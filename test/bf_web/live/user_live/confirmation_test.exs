defmodule BrilliantFantasticWeb.UserLive.ConfirmationTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import BrilliantFantastic.AccountsFixtures

  alias BrilliantFantastic.Accounts

  setup do
    %{user: user_fixture()}
  end

  test "opening the link does not use it up", %{conn: conn, user: user} do
    {token, _} = generate_user_magic_link_token(user)

    {:ok, lv, _html} = live(conn, ~p"/admin/sign-in/#{token}")
    assert has_element?(lv, "#confirm-sign-in-form")
    assert Accounts.get_user_by_magic_link_token(token)
  end

  test "pressing sign in signs in and uses up the link", %{conn: conn, user: user} do
    {token, _} = generate_user_magic_link_token(user)
    {:ok, lv, _html} = live(conn, ~p"/admin/sign-in/#{token}")

    form = form(lv, "#confirm-sign-in-form", %{"user" => %{"token" => token}})
    render_submit(form)

    conn = follow_trigger_action(form, conn)

    assert get_session(conn, :user_token)
    assert redirected_to(conn) == ~p"/admin/thoughts"
    refute Accounts.get_user_by_magic_link_token(token)
  end

  test "an invalid link sends you back to sign in", %{conn: conn} do
    {:error, {:live_redirect, %{to: path, flash: flash}}} =
      live(conn, ~p"/admin/sign-in/invalid-token")

    assert path == ~p"/admin/sign-in"
    assert flash["error"] =~ "invalid or has expired"
  end
end
