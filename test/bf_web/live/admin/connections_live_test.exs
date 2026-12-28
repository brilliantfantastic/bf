defmodule BrilliantFantasticWeb.Admin.ConnectionsLiveTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import BrilliantFantastic.ConnectionsFixtures

  alias BrilliantFantastic.Connections
  alias BrilliantFantastic.Connections.Bluesky

  test "requires sign-in", %{conn: conn} do
    conn = get(conn, ~p"/admin/connections")
    assert redirected_to(conn) == ~p"/admin/login"
  end

  describe "signed in" do
    setup :register_and_log_in_user

    test "shows both platforms as not connected", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/connections")

      assert lv |> element("#bluesky-connection [data-role=status]") |> render() =~
               "Not connected"

      assert lv |> element("#linkedin-connection [data-role=status]") |> render() =~
               "Not connected"

      assert lv |> element("#connect-bluesky") |> render() =~ "Connect"
      assert has_element?(lv, ~s|#connect-linkedin[href="/admin/connections/linkedin"]|)
    end

    test "connects Bluesky with the app password", %{conn: conn} do
      Req.Test.stub(Bluesky, &Req.Test.json(&1, bluesky_session_body()))
      {:ok, lv, _html} = live(conn, ~p"/admin/connections")

      lv |> element("#connect-bluesky") |> render_click()

      assert lv |> element("#bluesky-connection [data-role=status]") |> render() =~ "@bf.lol"
      assert lv |> element("#connect-bluesky") |> render() =~ "Reconnect"
      assert Connections.get_connection(:bluesky)
    end

    test "says when Bluesky refuses the app password", %{conn: conn} do
      Req.Test.stub(Bluesky, &Plug.Conn.send_resp(&1, 401, ""))
      {:ok, lv, _html} = live(conn, ~p"/admin/connections")

      assert lv |> element("#connect-bluesky") |> render_click() =~ "refused the app password"

      assert lv |> element("#bluesky-connection [data-role=status]") |> render() =~
               "Not connected"
    end

    test "shows how many days LinkedIn has left", %{conn: conn} do
      linkedin_connection_fixture(DateTime.add(DateTime.utc_now(), 12, :day))
      {:ok, lv, _html} = live(conn, ~p"/admin/connections")

      assert lv |> element("#linkedin-connection [data-role=status]") |> render() =~
               "Jamie Wright"

      assert lv |> element("#linkedin-connection [data-role=expiry]") |> render() =~
               "LinkedIn expires in 12 days"

      assert lv |> element("#connect-linkedin") |> render() =~ "Reconnect"
    end

    test "marks an expired LinkedIn connection", %{conn: conn} do
      linkedin_connection_fixture(DateTime.add(DateTime.utc_now(), -1, :day))
      {:ok, lv, _html} = live(conn, ~p"/admin/connections")

      assert lv |> element("#linkedin-connection [data-role=status]") |> render() =~ "Expired"
      refute has_element?(lv, "#linkedin-connection [data-role=expiry]")
    end

    test "disconnects a connection", %{conn: conn} do
      linkedin_connection_fixture()
      {:ok, lv, _html} = live(conn, ~p"/admin/connections")

      assert lv |> element("#disconnect-linkedin") |> render_click() =~ "LinkedIn disconnected"

      assert lv |> element("#linkedin-connection [data-role=status]") |> render() =~
               "Not connected"

      refute has_element?(lv, "#disconnect-linkedin")
      assert Connections.get_connection(:linkedin) == nil
    end

    test "offers Disconnect only for a saved connection", %{conn: conn} do
      bluesky_connection_fixture()
      {:ok, lv, _html} = live(conn, ~p"/admin/connections")

      assert has_element?(lv, "#disconnect-bluesky")
      refute has_element?(lv, "#disconnect-linkedin")
    end
  end
end
