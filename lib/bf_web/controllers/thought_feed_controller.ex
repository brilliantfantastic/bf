defmodule BrilliantFantasticWeb.ThoughtFeedController do
  @moduledoc """
  Serves Thoughts as an Atom feed at `/thoughts/feed.xml`, apart from the
  blog's, so people can follow them like a social account.
  """
  use BrilliantFantasticWeb, :controller

  alias BrilliantFantastic.Thoughts
  alias BrilliantFantasticWeb.ThoughtFeedXML

  # Feed readers only need what's new; the stream has the rest.
  @entries 50

  def index(conn, _params) do
    xml = ThoughtFeedXML.to_xml(Thoughts.recent(@entries), BrilliantFantasticWeb.Endpoint.url())

    conn
    |> put_resp_content_type("application/atom+xml")
    # Feeds are for readers, not search results.
    |> put_resp_header("x-robots-tag", "noindex")
    |> send_resp(200, xml)
  end
end
