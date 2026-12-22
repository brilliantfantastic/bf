defmodule BrilliantFantasticWeb.ThoughtFeedXML do
  @moduledoc """
  Renders Thoughts as an Atom feed (RFC 4287), served by `ThoughtFeedController`.
  """

  alias BrilliantFantastic.Thoughts.Thought
  alias BrilliantFantasticWeb.ThoughtComponents
  alias Phoenix.HTML.Safe

  @doc """
  Renders `thoughts`, newest first, as an Atom feed whose links start at
  `base`, such as `https://bf.lol`.
  """
  @spec to_xml([Thought.t()], String.t()) :: String.t()
  def to_xml(thoughts, base) do
    entries = Enum.map_join(thoughts, "\n", &entry(&1, base))

    """
    <?xml version="1.0" encoding="UTF-8"?>
    <feed xmlns="http://www.w3.org/2005/Atom">
      <title>Brilliant Fantastic Thoughts</title>
      <subtitle>Short thoughts by Jamie Wright</subtitle>
      <id>#{escape(base)}/thoughts</id>
      <link rel="alternate" type="text/html" href="#{escape(base)}/thoughts" />
      <link rel="self" type="application/atom+xml" href="#{escape(base)}/thoughts/feed.xml" />
      <updated>#{updated(thoughts)}</updated>
      <author><name>Jamie Wright</name></author>
    #{entries}
    </feed>
    """
  end

  defp entry(thought, base) do
    url = base <> ThoughtComponents.thought_path(thought)

    """
      <entry>
        <title>#{escape(ThoughtComponents.excerpt(thought))}</title>
        <id>#{escape(url)}</id>
        <link rel="alternate" type="text/html" href="#{escape(url)}" />
        <published>#{timestamp(thought.published_at)}</published>
        <updated>#{timestamp(last_changed(thought))}</updated>
        <content type="html">#{escape(content(thought))}</content>
      </entry>\
    """
  end

  defp content(thought) do
    %{t: thought}
    |> ThoughtComponents.feed_content()
    |> Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  defp updated([]), do: timestamp(DateTime.utc_now())

  defp updated(thoughts),
    do: thoughts |> Enum.map(&last_changed/1) |> Enum.max(DateTime) |> timestamp()

  defp last_changed(thought), do: thought.edited_at || thought.published_at

  defp timestamp(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp escape(value) do
    value |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()
  end
end
