defmodule BrilliantFantasticWeb.Admin.ThoughtComposerLiveTest do
  use BrilliantFantasticWeb.ConnCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import Phoenix.LiveViewTest
  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Connections.AtProto
  alias BrilliantFantastic.Media.Tigris
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{LinkPreview, Workers}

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

    test "fetches a card for the last link, which can be removed", %{conn: conn} do
      stub_link_preview(hold: true)
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      lv
      |> form("#thought-form", thought: %{body: "Look https://example.com/post"})
      |> render_change()

      # The fetch waits until the loading state has been seen.
      assert_receive {:fetching, fetch}
      assert has_element?(lv, "#link-card-loading")
      send(fetch, :go)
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

      {:ok, _lv, html} =
        lv |> element("#confirm-button") |> render_click() |> follow_redirect(conn)

      assert html =~ "is live"

      [thought] = Thoughts.list()
      assert thought.body == "Worth a read. https://example.com/post"
      assert thought.link_card.title == "Example post"
      assert String.starts_with?(thought.link_card.image_key, "thoughts/cards/")
      assert length(all_enqueued(worker: Workers.Echo)) == 2
    end

    test "the review marks links, hashtags and mentions as Bluesky will", %{conn: conn} do
      bluesky_connection_fixture()
      stub_link_preview()

      Req.Test.stub(AtProto, fn conn ->
        assert conn.request_path == "/xrpc/com.atproto.identity.resolveHandle"

        case conn.query_params["handle"] do
          "friend.example" -> Req.Test.json(conn, %{"did" => "did:plc:friend"})
          _ -> conn |> Plug.Conn.put_status(400) |> Req.Test.json(%{"error" => "InvalidRequest"})
        end
      end)

      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      lv
      |> form("#thought-form",
        thought: %{body: "Hi @friend.example and @nobody.example, see https://bf.lol. #elixir"}
      )
      |> render_change()

      lv |> form("#thought-form") |> render_submit()
      render_async(lv)

      marked = ~s|#review-bluesky-1 span.bsky-mark|
      assert has_element?(lv, marked, "@friend.example")
      refute has_element?(lv, ~s|#review-bluesky-1 span.bsky-mark-missing|, "@friend.example")
      assert has_element?(lv, ~s|#review-bluesky-1 span.bsky-mark-missing|, "@nobody.example")
      assert has_element?(lv, marked, "#elixir")
      assert has_element?(lv, marked, "https://bf.lol")
      refute has_element?(lv, marked, "https://bf.lol.")
    end

    test "the Bluesky thread shows under its switch, with handles and the card's post called out",
         %{conn: conn} do
      bluesky_connection_fixture()
      stub_link_preview()
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      lv
      |> form("#thought-form",
        thought: %{
          body: "Hi @someone.example\n---\nRead https://example.com/post today.\n---\nThe end."
        }
      )
      |> render_change()

      render_async(lv)

      assert has_element?(
               lv,
               "#platform-bluesky #bluesky-split-1 span.bsky-mark",
               "@someone.example"
             )

      assert has_element?(lv, "#bluesky-split-2 #bluesky-split-card")
      refute has_element?(lv, "#bluesky-split-3 #bluesky-split-card")
    end

    test "each place in the review folds away under its header", %{conn: conn} do
      bluesky_connection_fixture()
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

      lv |> form("#thought-form", thought: %{body: "Hello."}) |> render_change()
      lv |> form("#thought-form") |> render_submit()

      for section <- ~w(review-bluesky review-site) do
        assert has_element?(lv, ~s|##{section}-toggle[aria-expanded="true"]|)
        assert has_element?(lv, ~s|##{section}-toggle[aria-controls="#{section}-body"]|)
      end
    end
  end

  # With `hold: true`, the page fetch tells the test {:fetching, pid} and
  # waits for `:go` from it, so the test can see the card loading.
  defp stub_link_preview(opts \\ []) do
    png = Image.new!(20, 10, color: :blue) |> Image.write!(:memory, suffix: ".png")
    test = self()

    Req.Test.stub(LinkPreview, fn
      %{request_path: "/card.png"} = conn ->
        conn |> Plug.Conn.put_resp_content_type("image/png") |> Plug.Conn.send_resp(200, png)

      conn ->
        if opts[:hold] do
          send(test, {:fetching, self()})
          assert_receive :go, 5_000
        end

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
