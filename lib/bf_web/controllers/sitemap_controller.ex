defmodule BrilliantFantasticWeb.SitemapController do
  @moduledoc """
  Serves an XML sitemap at `/sitemap.xml`.

  Static routes are listed explicitly; blog posts and talk pages are pulled from
  `Blog` and `Talks` (compiled in at build time by NimblePublisher), and
  Thoughts from the database. Every URL is absolute
  and uses the canonical (slash-free) form the pages declare in their
  `<link rel="canonical">` tags.
  """
  use BrilliantFantasticWeb, :controller

  alias BrilliantFantastic.Blog
  alias BrilliantFantastic.Talks
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantasticWeb.SitemapHTML
  alias BrilliantFantasticWeb.ThoughtComponents

  # Canonical paths for the static pages.
  @static_paths ["/", "/blog", "/projects", "/for_hire"]

  def index(conn, _params) do
    base = BrilliantFantasticWeb.Endpoint.url()

    static_urls = Enum.map(@static_paths, fn path -> %{loc: base <> path} end)

    published_blog_post_urls =
      Enum.map(Blog.published_posts(), fn post ->
        %{loc: base <> "/blog/#{post.id}", lastmod: Date.to_iso8601(post.date)}
      end)

    published_talk_urls =
      Enum.map(Talks.published_talks(), fn talk ->
        %{loc: base <> "/jamie/talks/#{talk.id}/thankyou", lastmod: Date.to_iso8601(talk.date)}
      end)

    sitemap_urls =
      static_urls ++ published_blog_post_urls ++ published_talk_urls ++ thought_urls(base)

    xml = SitemapHTML.to_xml(sitemap_urls)

    conn
    |> put_resp_content_type("application/xml")
    |> send_resp(200, xml)
  end

  # The stream, dated by its latest change, then every Thought at its
  # permanent address.
  defp thought_urls(base) do
    if Thoughts.enabled?() do
      thoughts = Thoughts.list()

      stream =
        case Enum.map(thoughts, &changed/1) do
          [] -> %{loc: base <> "/thoughts"}
          changes -> %{loc: base <> "/thoughts", lastmod: day(Enum.max(changes, DateTime))}
        end

      [stream | Enum.map(thoughts, &thought_url(base, &1))]
    else
      []
    end
  end

  defp thought_url(base, thought) do
    %{loc: base <> ThoughtComponents.thought_path(thought), lastmod: day(changed(thought))}
  end

  defp changed(thought), do: thought.edited_at || thought.published_at
  defp day(at), do: at |> DateTime.to_date() |> Date.to_iso8601()
end
