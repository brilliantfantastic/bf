defmodule BrilliantFantasticWeb.ThoughtLiveTest do
  use BrilliantFantasticWeb.ConnCase

  import Phoenix.LiveViewTest

  alias BrilliantFantastic.{Media, Thoughts}

  import BrilliantFantastic.ThoughtsFixtures

  setup do
    stream_fixture()
    :ok
  end

  describe "ThoughtLive.Index" do
    test "renders the Logbook, with links to each Thought", %{conn: conn} do
      [newest | _] = Thoughts.list()
      {:ok, view, _html} = live(conn, ~p"/thoughts")
      assert has_element?(view, "#thoughts-logbook")
      assert has_element?(view, "#thoughts-logbook a[href='/thoughts/#{newest.number}']")
    end

    test "renders every view, with the fantastic view buttons", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/thoughts")
      assert has_element?(view, ".thoughts-view-billboard #thoughts-billboard")
      assert has_element?(view, ".thoughts-view-pinboard #thoughts-pinboard")

      for name <- ~w(logbook billboard pinboard) do
        assert has_element?(
                 view,
                 "#thoughts-view-switcher button[data-thoughts-view-button='#{name}']"
               )
      end
    end
  end

  describe "chains and parts" do
    test "the Logbook indents follow-ups under the first Thought of their chain", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/thoughts")

      assert has_element?(
               view,
               "#thoughts-logbook .logbook-chain .logbook-entry + .logbook-entry"
             )
    end

    test "a Thought split with --- shows one Thought with a rule between its parts",
         %{conn: conn} do
      thought = thought_fixture(%{body: "First part.\n---\nSecond part."})

      {:ok, view, _html} = live(conn, ~p"/thoughts/#{thought.number}")

      assert has_element?(view, "#thought-logbook .thought-body hr.thought-break")
      assert has_element?(view, "#thought-logbook .thought-body p", "Second part.")
      refute has_element?(view, "#thought-logbook .thought-body", "---")
    end
  end

  describe "ThoughtLive.Show" do
    test "renders a Thought with its chain and Echo links", %{conn: conn} do
      [first, second | _] = Enum.find(Thoughts.chains(Thoughts.list()), &(length(&1) > 1))
      {:ok, view, _html} = live(conn, ~p"/thoughts/#{second.number}")
      assert has_element?(view, "#thought-logbook .logbook-entry.is-current")
      assert has_element?(view, "#thought-logbook a[href='/thoughts/#{first.number}']")
      assert has_element?(view, "#thought-logbook a.thought-echo", "Bluesky")
    end

    test "renders a Thought's photos with alt text", %{conn: conn} do
      thought = Enum.find(Thoughts.list(), &(&1.images != []))
      {:ok, view, _html} = live(conn, ~p"/thoughts/#{thought.number}")
      assert has_element?(view, "#thought-logbook .thought-images img[alt]")
    end

    test "shows a link's preview in place of the link it ends with", %{conn: conn} do
      thought =
        Enum.find(Thoughts.list(), fn t ->
          t.link_card && t.link_card.image_key && String.ends_with?(t.body, t.link_card.url)
        end)

      {:ok, view, _html} = live(conn, ~p"/thoughts/#{thought.number}")
      card = "#thought-logbook a.link-card[href='#{thought.link_card.url}']"
      assert has_element?(view, card <> " img[src='#{Media.url(thought.link_card.image_key)}']")

      refute has_element?(
               view,
               "#thought-logbook .thought-body a[href='#{thought.link_card.url}']"
             )
    end

    test "plays a video inline", %{conn: conn} do
      thought = Enum.find(Thoughts.list(), & &1.video)
      {:ok, view, _html} = live(conn, ~p"/thoughts/#{thought.number}")

      assert has_element?(
               view,
               "#thought-logbook video[src='#{Media.url(thought.video.key)}'][controls]"
             )
    end

    test "shows the post a quote post quotes", %{conn: conn} do
      thought = Enum.find(Thoughts.list(), & &1.quote)
      {:ok, view, _html} = live(conn, ~p"/thoughts/#{thought.number}")
      card = "#thought-logbook a.quote-card[href='#{thought.quote.url}']"
      assert has_element?(view, card <> " img[src='#{Media.url(thought.quote.avatar_key)}']")
      refute has_element?(view, "#thought-logbook .thought-body a[href*='bsky.app']")
    end

    test "photos and videos open in the full-size viewer", %{conn: conn} do
      photo = Enum.find(Thoughts.list(), &(&1.images != []))
      {:ok, view, _html} = live(conn, ~p"/thoughts/#{photo.number}")
      assert has_element?(view, "dialog#thought-viewer")
      [image | _] = photo.images

      assert has_element?(
               view,
               "#thought-logbook button.thought-zoom[data-viewer-src='#{Media.url(image.key)}']"
             )

      video = Enum.find(Thoughts.list(), & &1.video)
      {:ok, view, _html} = live(conn, ~p"/thoughts/#{video.number}")
      assert has_element?(view, "#thought-logbook button[data-viewer-type='video']")
    end

    test "links off the site open in a new tab, and links to bf.lol don't", %{conn: conn} do
      outside = Enum.find(Thoughts.list(), &(&1.link_card && &1.link_card.url =~ "youtube.com"))
      {:ok, view, _html} = live(conn, ~p"/thoughts/#{outside.number}")
      assert has_element?(view, "#thought-logbook a.link-card[target='_blank'][rel~='noopener']")
      assert has_element?(view, "#thought-logbook a.thought-echo[target='_blank']")

      own = Enum.find(Thoughts.list(), &(&1.link_card && &1.link_card.url =~ "bf.lol/blog"))
      {:ok, view, _html} = live(conn, ~p"/thoughts/#{own.number}")
      assert has_element?(view, "#thought-logbook a.link-card:not([target])")
    end

    test "answers 410 for a deleted Thought", %{conn: conn} do
      {:ok, _deleted} = 5 |> Thoughts.get_by_number() |> Thoughts.delete_thought()

      assert_error_sent 410, fn -> get(conn, ~p"/thoughts/5") end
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

  describe "remembered choices" do
    test "the theme and view cookies are on the page from the first render", %{conn: conn} do
      html =
        conn
        |> put_req_cookie("bf_theme", "fantastic")
        |> put_req_cookie("bf_thoughts_view", "pinboard")
        |> get(~p"/thoughts")
        |> html_response(200)

      [root] = html |> LazyHTML.from_document() |> LazyHTML.query("html") |> Enum.to_list()
      assert LazyHTML.attribute(root, "data-theme") == ["fantastic"]
      assert LazyHTML.attribute(root, "data-thoughts-view") == ["pinboard"]
    end

    test "cookies with anything else are ignored", %{conn: conn} do
      html =
        conn
        |> put_req_cookie("bf_theme", "<script>")
        |> put_req_cookie("bf_thoughts_view", "sideways")
        |> get(~p"/thoughts")
        |> html_response(200)

      [root] = html |> LazyHTML.from_document() |> LazyHTML.query("html") |> Enum.to_list()
      assert LazyHTML.attribute(root, "data-theme") == []
      assert LazyHTML.attribute(root, "data-thoughts-view") == []
    end
  end
end
