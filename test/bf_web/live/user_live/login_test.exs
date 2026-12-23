defmodule BrilliantFantasticWeb.UserLive.LoginTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Swoosh.TestAssertions
  import BrilliantFantastic.AccountsFixtures

  alias BrilliantFantastic.Accounts

  test "renders the sign-in form", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/sign-in")
    assert has_element?(lv, "#sign-in-form")
  end

  test "emails a link to the admin address", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/sign-in")

    {:ok, _lv, html} =
      lv
      |> form("#sign-in-form", user: %{email: Accounts.admin_email()})
      |> render_submit()
      |> follow_redirect(conn, ~p"/admin/sign-in")

    assert html =~ "Check your email"
    assert_email_sent(to: Accounts.admin_email())
  end

  test "gives the same reply and sends nothing for any other address", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/sign-in")

    {:ok, _lv, html} =
      lv
      |> form("#sign-in-form", user: %{email: "someone@example.com"})
      |> render_submit()
      |> follow_redirect(conn, ~p"/admin/sign-in")

    assert html =~ "Check your email"
    assert_no_email_sent()
  end

  test "sends a signed-in user on to the admin", %{conn: conn} do
    conn = log_in_user(conn, user_fixture())
    assert {:error, {:live_redirect, %{to: "/admin/thoughts"}}} = live(conn, ~p"/admin/sign-in")
  end
end
