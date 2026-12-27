defmodule BrilliantFantasticWeb.AdminControllerTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  test "sends a signed-out visitor to /admin/login", %{conn: conn} do
    conn = get(conn, ~p"/admin")
    assert redirected_to(conn) == ~p"/admin/login"
  end

  describe "signed in" do
    setup :register_and_log_in_user

    test "goes to the Thoughts page", %{conn: conn} do
      conn = get(conn, ~p"/admin")
      assert redirected_to(conn) == ~p"/admin/thoughts"
    end
  end
end
