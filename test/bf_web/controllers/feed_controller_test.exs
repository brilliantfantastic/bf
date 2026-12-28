defmodule BrilliantFantasticWeb.FeedControllerTest do
  use BrilliantFantasticWeb.ConnCase

  alias BrilliantFantastic.Blog

  test "GET /blog/feed.xml returns an Atom feed", %{conn: conn} do
    conn = get(conn, ~p"/blog/feed.xml")

    assert ["application/atom+xml" <> _] = get_resp_header(conn, "content-type")
    assert get_resp_header(conn, "x-robots-tag") == ["noindex"]

    feed = conn |> response(200) |> LazyHTML.from_document()
    assert feed |> LazyHTML.query("feed > id") |> LazyHTML.text() =~ "/blog"
  end

  test "the feed has every published post, newest first", %{conn: conn} do
    feed = conn |> get(~p"/blog/feed.xml") |> response(200) |> LazyHTML.from_document()

    ids = feed |> LazyHTML.query("entry > id") |> Enum.map(&LazyHTML.text/1)

    assert ids ==
             Enum.map(
               Blog.published_posts(),
               &"#{BrilliantFantasticWeb.Endpoint.url()}/blog/#{&1.id}"
             )
  end

  test "the feed leaves out unpublished posts", %{conn: conn} do
    body = conn |> get(~p"/blog/feed.xml") |> response(200)

    for post <- Blog.all_posts() -- Blog.published_posts() do
      refute body =~ "/blog/#{post.id}</id>"
    end
  end

  test "pages point feed readers at the feed", %{conn: conn} do
    html = conn |> get(~p"/projects") |> html_response(200) |> LazyHTML.from_document()

    hrefs =
      html
      |> LazyHTML.query(~s(link[rel="alternate"][type="application/atom+xml"]))
      |> LazyHTML.attribute("href")

    assert "#{BrilliantFantasticWeb.Endpoint.url()}/blog/feed.xml" in hrefs
  end
end
