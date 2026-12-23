defmodule BrilliantFantasticWeb.Admin.ThoughtsLiveTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "requires sign-in", %{conn: conn} do
    conn = get(conn, ~p"/admin/thoughts")
    assert redirected_to(conn) == ~p"/admin/sign-in"
  end

  describe "signed in" do
    setup :register_and_log_in_user

    test "renders", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")
      assert has_element?(lv, "#sign-out-link")
    end
  end
end
