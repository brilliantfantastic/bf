defmodule BrilliantFantasticWeb.Admin.ThoughtComposerPhotosTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import BrilliantFantastic.ConnectionsFixtures

  alias BrilliantFantastic.Media.Tigris
  alias BrilliantFantastic.Thoughts

  setup :register_and_log_in_user

  setup do
    bluesky_connection_fixture()
    linkedin_connection_fixture()
    test = self()

    Req.Test.stub(Tigris, fn conn ->
      send(test, {:put, conn.request_path})
      Plug.Conn.send_resp(conn, 200, "")
    end)

    :ok
  end

  defp jpeg(width \\ 40, height \\ 30) do
    Image.new!(width, height, color: :green) |> Image.write!(:memory, suffix: ".jpg")
  end

  # One file at a time: LiveViewTest's upload client stops once the first
  # of several files in one input is consumed, which a browser doesn't.
  defp upload(lv, files) do
    for {name, content} <- files do
      lv
      |> file_input("#thought-form", :photos, [
        %{name: name, content: content, type: "image/jpeg"}
      ])
      |> render_upload(name)

      # Processing a photo can take longer than the default 100ms on CI.
      render_async(lv, 2_000)
    end
  end

  defp write(lv, body, alts \\ %{}) do
    photos = Map.new(alts, fn {id, alt} -> {id, %{alt: alt}} end)
    lv |> form("#thought-form", thought: %{body: body}, photos: photos) |> render_change()
  end

  defp photo_ids(lv) do
    lv
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#photo-list textarea")
    |> LazyHTML.attribute("id")
    |> Enum.map(&String.replace_prefix(&1, "photo-alt-", ""))
  end

  test "a photo is stored as it's added, and needs alt text before review", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    write(lv, "A view.")

    upload(lv, [{"view.jpg", jpeg()}])

    uploads = Application.fetch_env!(:bf, :media_uploads_bucket)
    assert_received {:put, "/" <> path}
    assert String.starts_with?(path, uploads <> "/thoughts/photos/")
    assert_received {:put, "/media.bf.lol/thoughts/photos/" <> _}

    [id] = photo_ids(lv)
    assert has_element?(lv, ~s|#photo-#{id} img[src^="https://media.bf.lol/thoughts/photos/"]|)
    assert has_element?(lv, "#review-button[disabled]")
    assert has_element?(lv, "#photos-not-ready", "alt text")

    write(lv, "A view.", %{id => "   "})
    assert has_element?(lv, "#review-button[disabled]")

    write(lv, "A view.", %{id => "Hills under snow"})
    refute has_element?(lv, "#review-button[disabled]")
  end

  test "the review shows the photos on the site page, and publishing saves them", %{
    conn: conn
  } do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    write(lv, "Two views.")
    upload(lv, [{"one.jpg", jpeg(40, 30)}, {"two.jpg", jpeg(30, 40)}])
    [one, two] = photo_ids(lv)
    write(lv, "Two views.", %{one => "The first", two => "The second"})

    lv |> form("#thought-form") |> render_submit()

    assert has_element?(lv, ~s|#review-site img[alt="The first"]|)
    assert has_element?(lv, ~s|#review-site img[alt="The second"]|)
    assert has_element?(lv, ~s|#review-bluesky-1 #review-bluesky-photos img[alt="The first"]|)
    assert has_element?(lv, ~s|#review-linkedin-photos img[alt="The first"]|)
    assert has_element?(lv, ~s|#review-linkedin-photos img[alt="The second"]|)

    {:ok, _lv, _html} =
      lv |> element("#confirm-button") |> render_click() |> follow_redirect(conn)

    [thought] = Thoughts.list()

    assert [
             %{alt: "The first", width: 40, height: 30, key: "thoughts/photos/" <> _},
             %{alt: "The second", width: 30, height: 40}
           ] = thought.images
  end

  test "on Bluesky, the photos go on the first post instead of the link card", %{conn: conn} do
    Req.Test.stub(BrilliantFantastic.Thoughts.LinkPreview, fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("text/html")
      |> Plug.Conn.send_resp(200, ~s|<meta property="og:title" content="Example post">|)
    end)

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    write(lv, "A view. https://example.com/post\n---\nMore.")
    render_async(lv)
    assert has_element?(lv, "#bluesky-split-card")

    upload(lv, [{"view.jpg", jpeg()}])
    [id] = photo_ids(lv)
    write(lv, "A view. https://example.com/post\n---\nMore.", %{id => "Hills"})

    assert has_element?(lv, "#bluesky-split-1 #bluesky-split-photos", "1 photo")
    refute has_element?(lv, "#bluesky-split-card")

    lv |> form("#thought-form") |> render_submit()

    assert has_element?(lv, ~s|#review-bluesky-1 #review-bluesky-photos img[alt="Hills"]|)
    assert has_element?(lv, "#review-bluesky-1", "https://example.com/post")
    refute has_element?(lv, "#review-bluesky", "Example post")
  end

  test "on LinkedIn, the photos go out instead of the link card", %{conn: conn} do
    Req.Test.stub(BrilliantFantastic.Thoughts.LinkPreview, fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("text/html")
      |> Plug.Conn.send_resp(200, ~s|<meta property="og:title" content="Example post">|)
    end)

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    write(lv, "A view. https://example.com/post")
    render_async(lv)
    upload(lv, [{"view.jpg", jpeg()}])
    [id] = photo_ids(lv)
    write(lv, "A view. https://example.com/post", %{id => "Hills"})

    lv |> form("#thought-form") |> render_submit()

    assert has_element?(lv, ~s|#review-linkedin-photos img[alt="Hills"]|)
    assert has_element?(lv, "#review-linkedin", "https://example.com/post")
    refute has_element?(lv, "#review-linkedin", "Example post")
    assert has_element?(lv, "#review-site", "Example post")
  end

  test "a photo that can't be read is turned away", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    write(lv, "Oops.")

    upload(lv, [{"broken.jpg", "not really a jpeg"}])

    assert has_element?(lv, "#photo-error", "couldn't be read")
    assert photo_ids(lv) == []
    refute_received {:put, _path}
    refute has_element?(lv, "#review-button[disabled]")
  end

  test "a photo can be removed", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    write(lv, "Never mind.")
    upload(lv, [{"view.jpg", jpeg()}])
    [id] = photo_ids(lv)

    lv |> element("#remove-photo-#{id}") |> render_click()

    assert photo_ids(lv) == []
    refute has_element?(lv, "#review-button[disabled]")
  end

  test "takes up to 4 photos", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    write(lv, "Lots.")

    upload(lv, for(n <- 1..4, do: {"#{n}.jpg", jpeg()}))

    assert length(photo_ids(lv)) == 4
    assert has_element?(lv, "#add-photos.hidden")
  end

  test "accepts JPEGs only", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")

    input =
      file_input(lv, "#thought-form", :photos, [
        %{name: "photo.heic", content: "heic bytes", type: "image/heic"}
      ])

    assert {:error, [[_ref, :not_accepted]]} = render_upload(input, "photo.heic")
  end
end
