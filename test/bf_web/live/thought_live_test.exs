defmodule BrilliantFantasticWeb.ThoughtLiveTest do
  use BrilliantFantasticWeb.ConnCase

  import Phoenix.LiveViewTest

  describe "ThoughtLive.Index" do
    test "renders the Logbook, with links to each Thought", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/thoughts")
      assert has_element?(view, "#thoughts-logbook")
      assert has_element?(view, "#thoughts-logbook a[href='/thoughts/48']")
    end

    test "the fantastic toggle picks a look", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/thoughts")
      render_click(view, "randomize-direction", %{})
      assert has_element?(view, "#thoughts-logbook")
    end
  end

  describe "ThoughtLive.Show" do
    test "renders a Thought with its chain and Echo links", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/thoughts/45")
      assert has_element?(view, "#thought-logbook .logbook-entry.is-current")
      assert has_element?(view, "#thought-logbook a[href='/thoughts/43']")
      assert has_element?(view, "#thought-logbook a.thought-echo")
    end

    test "renders a Thought with only a photo", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/thoughts/39")
      assert has_element?(view, "#thought-logbook .thought-images img[alt]")
    end

    test "redirects to the stream for a missing Thought", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/thoughts"}}} = live(conn, ~p"/thoughts/9999")
      assert {:error, {:live_redirect, %{to: "/thoughts"}}} = live(conn, ~p"/thoughts/nope")
    end
  end

  test "the home page shows the latest Thoughts", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    assert has_element?(view, "#thoughts-home-logbook a[href='/thoughts']")
  end
end
