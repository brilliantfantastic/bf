defmodule BrilliantFantasticWeb.FeedController do
  @moduledoc """
  Serves the blog's Atom feed at `/blog/feed.xml`, so feed readers pick up new
  posts. Every published post is in it, newest first, with its full text.
  """
  use BrilliantFantasticWeb, :controller

  alias BrilliantFantastic.Blog
  alias BrilliantFantasticWeb.FeedXML

  def index(conn, _params) do
    xml = FeedXML.to_xml(Blog.published_posts(), BrilliantFantasticWeb.Endpoint.url())

    conn
    |> put_resp_content_type("application/atom+xml")
    # Feeds are for readers, not search results.
    |> put_resp_header("x-robots-tag", "noindex")
    |> send_resp(200, xml)
  end
end
