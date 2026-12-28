defmodule BrilliantFantasticWeb.ThoughtFeedControllerTest do
  use BrilliantFantasticWeb.ConnCase

  import BrilliantFantastic.ThoughtsFixtures

  setup do
    %{stream: stream_fixture()}
  end

  defp feed(conn) do
    conn |> get(~p"/thoughts/feed.xml") |> response(200) |> LazyHTML.from_document()
  end

  test "GET /thoughts/feed.xml returns an Atom feed", %{conn: conn} do
    conn = get(conn, ~p"/thoughts/feed.xml")

    assert ["application/atom+xml" <> _] = get_resp_header(conn, "content-type")
    assert get_resp_header(conn, "x-robots-tag") == ["noindex"]
  end

  test "has every Thought, newest first, at its permanent address", %{conn: conn} do
    ids = conn |> feed() |> LazyHTML.query("entry > id") |> Enum.map(&LazyHTML.text/1)
    base = BrilliantFantasticWeb.Endpoint.url()

    numbers = BrilliantFantastic.Thoughts.list() |> Enum.map(& &1.number)
    assert ids == Enum.map(numbers, &"#{base}/thoughts/#{&1}")
  end

  test "each entry carries the Thought's text and media", %{conn: conn, stream: stream} do
    entry =
      conn
      |> feed()
      |> LazyHTML.query("entry")
      |> Enum.find(
        &(LazyHTML.text(LazyHTML.query(&1, "id")) =~ "/thoughts/#{stream.photo.number}")
      )

    content = entry |> LazyHTML.query("content") |> LazyHTML.text() |> LazyHTML.from_fragment()

    assert [src] = content |> LazyHTML.query("img") |> LazyHTML.attribute("src")
    assert src =~ "https://media.bf.lol/"
  end

  test "pages point feed readers at the Thoughts feed", %{conn: conn} do
    html = conn |> get(~p"/projects") |> html_response(200) |> LazyHTML.from_document()

    hrefs =
      html
      |> LazyHTML.query(~s(link[rel="alternate"][type="application/atom+xml"]))
      |> LazyHTML.attribute("href")

    assert "#{BrilliantFantasticWeb.Endpoint.url()}/thoughts/feed.xml" in hrefs
  end
end
