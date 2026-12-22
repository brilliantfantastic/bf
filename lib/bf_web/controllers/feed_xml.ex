defmodule BrilliantFantasticWeb.FeedXML do
  @moduledoc """
  Renders the blog's Atom feed (RFC 4287) served by `FeedController`.
  """

  alias BrilliantFantastic.Blog.Post

  @doc """
  Renders `posts`, newest first, as an Atom feed whose links start at `base`,
  such as `https://bf.lol`.

  Each entry carries the post's full HTML. `xml:base` lets readers resolve the
  site-relative links and images inside it.
  """
  @spec to_xml([Post.t()], String.t()) :: String.t()
  def to_xml(posts, base) do
    entries = Enum.map_join(posts, "\n", &entry(&1, base))

    """
    <?xml version="1.0" encoding="UTF-8"?>
    <feed xmlns="http://www.w3.org/2005/Atom" xml:base="#{escape(base)}/">
      <title>Brilliant Fantastic</title>
      <subtitle>Posts by Jamie Wright</subtitle>
      <id>#{escape(base)}/blog</id>
      <link rel="alternate" type="text/html" href="#{escape(base)}/blog" />
      <link rel="self" type="application/atom+xml" href="#{escape(base)}/blog/feed.xml" />
      <updated>#{updated(posts)}</updated>
      <author><name>Jamie Wright</name></author>
    #{entries}
    </feed>
    """
  end

  defp entry(post, base) do
    url = "#{base}/blog/#{post.id}"

    """
      <entry>
        <title>#{escape(post.title)}</title>
        <id>#{escape(url)}</id>
        <link rel="alternate" type="text/html" href="#{escape(url)}" />
        <published>#{timestamp(post.date)}</published>
        <updated>#{timestamp(post.date)}</updated>
        <author><name>#{escape(post.author)}</name></author>
        <summary>#{escape(post.summary)}</summary>
        <content type="html">#{escape(content(post))}</content>
      </entry>\
    """
  end

  # The cover leads the content, as it leads the page.
  defp content(%{cover_image_url: nil, body: body}), do: body

  defp content(%{cover_image_url: url, cover_image_alt: alt, body: body}) do
    cover = ~s(<p><img src="#{escape(url)}" alt="#{escape(alt || "")}" /></p>)
    cover <> "\n" <> body
  end

  defp updated([]), do: timestamp(Date.utc_today())
  defp updated([newest | _]), do: timestamp(newest.date)

  # Posts are dated by day, so their entries are stamped at midnight UTC.
  defp timestamp(date), do: Date.to_iso8601(date) <> "T00:00:00Z"

  defp escape(value) do
    value |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()
  end
end
