defmodule BrilliantFantasticWeb.Admin.ThoughtComposerLiveTest do
  use BrilliantFantasticWeb.ConnCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import Phoenix.LiveViewTest
  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Media.Tigris
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{LinkPreview, PublishEcho}

  test "requires sign-in", %{conn: conn} do
    conn = get(conn, ~p"/admin/thoughts/new")
    assert redirected_to(conn) == ~p"/admin/login"
  end

  describe "signed in" do
    setup :register_and_log_in_user

    test "switches start as on the last Thought", %{conn: conn} do
      bluesky_connection_fixture()
      linkedin_connection_fixture()
      thought_fixture(%{echoes: [%{platform: "linkedin", state: :pending}]})

      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      assert has_element?(lv, ~s|#toggle-linkedin[aria-checked="true"]|)
      assert has_element?(lv, ~s|#toggle-bluesky[aria-checked="false"]|)

      lv |> element("#toggle-bluesky") |> render_click()
      assert has_element?(lv, ~s|#toggle-bluesky[aria-checked="true"]|)
    end

    test "a platform that needs reconnecting is off, with a link to reconnect", %{conn: conn} do
      bluesky_connection_fixture()

      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      assert has_element?(lv, ~s|#toggle-bluesky[aria-checked="true"]|)
      assert has_element?(lv, ~s|#toggle-linkedin[aria-checked="false"][disabled]|)
      assert has_element?(lv, ~s|#reconnect-linkedin[href="/admin/connections"]|)
      refute has_element?(lv, "#reconnect-bluesky")
    end

    test "shows the Bluesky split as the text is written", %{conn: conn} do
      bluesky_connection_fixture()
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      assert has_element?(lv, "#review-button[disabled]")

      lv |> form("#thought-form", thought: %{body: "One.\n---\nTwo."}) |> render_change()

      assert has_element?(lv, "#bluesky-split-1", "One.")
      assert has_element?(lv, "#bluesky-split-2", "Two.")
      refute has_element?(lv, "#review-button[disabled]")
    end

    test "a Thought too long for LinkedIn can't be reviewed while LinkedIn is on", %{conn: conn} do
      linkedin_connection_fixture()
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      lv
      |> form("#thought-form", thought: %{body: String.duplicate("a ", 1600)})
      |> render_change()

      assert has_element?(lv, "#review-button[disabled]")

      lv |> element("#toggle-linkedin") |> render_click()
      refute has_element?(lv, "#review-button[disabled]")
    end

    test "picks up the draft the browser kept", %{conn: conn} do
      bluesky_connection_fixture()
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      render_hook(lv, "restore", %{"body" => "Half a thought"})

      assert has_element?(lv, "#thought-body", "Half a thought")
      assert has_element?(lv, "#draft-restored")
      assert has_element?(lv, "#bluesky-split-1", "Half a thought")

      # Text already typed wins over a kept draft.
      render_hook(lv, "restore", %{"body" => "Something older"})
      assert has_element?(lv, "#thought-body", "Half a thought")
    end

    test "fetches a card for the last link, which can be removed", %{conn: conn} do
      stub_link_preview()
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      lv
      |> form("#thought-form", thought: %{body: "Look https://example.com/post"})
      |> render_change()

      assert has_element?(lv, "#link-card-loading")
      render_async(lv)
      assert has_element?(lv, "#link-card", "Example post")

      lv |> element("#remove-card") |> render_click()
      refute has_element?(lv, "#link-card")

      # Removed stays removed while the link is the same.
      lv
      |> form("#thought-form", thought: %{body: "Look again https://example.com/post"})
      |> render_change()

      refute has_element?(lv, "#link-card-loading")
    end

    test "reviews each platform and the site page, then publishes", %{conn: conn} do
      bluesky_connection_fixture()
      linkedin_connection_fixture()
      stub_link_preview()

      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      lv
      |> form("#thought-form", thought: %{body: "Worth a read. https://example.com/post"})
      |> render_change()

      render_async(lv)
      lv |> form("#thought-form") |> render_submit()

      assert has_element?(lv, "#review-bluesky-1", "Worth a read.")
      refute has_element?(lv, "#review-bluesky-1", "https://example.com/post")
      assert has_element?(lv, "#review-bluesky-1", "Example post")
      assert has_element?(lv, "#review-linkedin", "Example post")
      assert has_element?(lv, "#review-site", "Worth a read.")

      lv |> element("#back-button") |> render_click()
      assert has_element?(lv, "#thought-body", "Worth a read.")
      lv |> form("#thought-form") |> render_submit()

      published = lv |> element("#confirm-button") |> render_click()
      assert_push_event(lv, "draft:clear", %{})
      {:ok, _lv, html} = follow_redirect(published, conn)

      assert html =~ "is live"

      [thought] = Thoughts.list()
      assert thought.body == "Worth a read. https://example.com/post"
      assert thought.link_card.title == "Example post"
      assert String.starts_with?(thought.link_card.image_key, "thoughts/cards/")
      assert length(all_enqueued(worker: PublishEcho)) == 2
    end
  end

  defp stub_link_preview do
    png = Image.new!(20, 10, color: :blue) |> Image.write!(:memory, suffix: ".png")

    Req.Test.stub(LinkPreview, fn
      %{request_path: "/card.png"} = conn ->
        conn |> Plug.Conn.put_resp_content_type("image/png") |> Plug.Conn.send_resp(200, png)

      conn ->
        conn
        |> Plug.Conn.put_resp_content_type("text/html")
        |> Plug.Conn.send_resp(200, """
        <meta property="og:title" content="Example post">
        <meta property="og:image" content="/card.png">
        """)
    end)

    Req.Test.stub(Tigris, &Plug.Conn.send_resp(&1, 200, ""))
  end
end
