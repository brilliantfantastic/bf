defmodule BrilliantFantastic.Thoughts.Text.Bluesky do
  @moduledoc """
  A Thought's text as Bluesky gets it: a thread of posts of up to 300
  graphemes each. See `BrilliantFantastic.Thoughts.Text` for what all
  places share.
  """

  alias BrilliantFantastic.Thoughts.Text

  @limit 300
  @link ~r{https?://[^\s]+}u
  @trailing_punctuation ~r/[.,;:!?)\]}"'”’]+$/u
  # A handle is a domain name, after a space, an opening bracket or the start.
  @mention ~r/(?<=^|[\s(])@([a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*\.[a-z][a-z0-9-]*[a-z0-9])/iu
  @hashtag ~r/(?<=^|\s)[#＃](\S+)/u
  @tag_limit 64
  # A sentence ends with . ! ? or …, maybe followed by closing quotes or
  # brackets, then a space. A blank line ends one too.
  @sentence_end ~r/[.!?…]["'”’)\]]*(?=\s)|\n[ \t]*\n/u

  @doc "The most graphemes a post holds."
  @spec limit() :: pos_integer()
  def limit, do: @limit

  @doc """
  The text as a thread, one string per post. The card's link is
  left out, a `---` line starts a new post, and any part longer than 300
  graphemes splits at the last sentence end that leaves the post at least
  half full, or else at the last space. A word longer than a whole post is
  cut where the post is full.
  """
  @spec thread(String.t(), String.t() | nil) :: [String.t()]
  def thread(text, card_url) do
    text
    |> Text.without_card_link(card_url)
    |> Text.sections()
    |> Enum.flat_map(&split_section/1)
  end

  @doc """
  Which post of a thread (counting from 0) gets the link card: the one
  that still holds its link, or the last when the card stands in for a
  link that ended the text.
  """
  @spec card_index([String.t()], String.t()) :: non_neg_integer()
  def card_index(thread, card_url) do
    Enum.find_index(thread, &String.contains?(&1, card_url)) || max(length(thread) - 1, 0)
  end

  @doc "The handles a post mentions, each once, for `facets/2` to resolve."
  @spec handles(String.t()) :: [String.t()]
  def handles(text) do
    @mention |> Regex.scan(text, capture: :all_but_first) |> List.flatten() |> Enum.uniq()
  end

  @doc """
  A post split for showing it as Bluesky will: `{kind, text}` for each
  facet, where kind is `:link`, `:mention` or `:tag`, and plain strings
  around them. Takes the same `resolve_handle` as `facets/2`. A handle it
  doesn't resolve is `{:handle, text}`: written as a mention, but sent as
  plain text.
  """
  @spec segments(String.t(), (String.t() -> String.t() | nil)) ::
          [String.t() | {:link | :mention | :handle | :tag, String.t()}]
  def segments(text, resolve_handle) do
    {segments, rest} =
      text
      |> facets(&(resolve_handle.(&1) || :unresolved))
      |> Enum.reduce({[], 0}, fn %{"index" => index, "features" => [feature]}, {acc, from} ->
        %{"byteStart" => start, "byteEnd" => stop} = index
        span = {kind(feature), binary_part(text, start, stop - start)}
        {acc ++ plain(text, from, start) ++ [span], stop}
      end)

    segments ++ plain(text, rest, byte_size(text))
  end

  defp kind(%{"$type" => "app.bsky.richtext.facet#link"}), do: :link
  defp kind(%{"$type" => "app.bsky.richtext.facet#mention", "did" => :unresolved}), do: :handle
  defp kind(%{"$type" => "app.bsky.richtext.facet#mention"}), do: :mention
  defp kind(%{"$type" => "app.bsky.richtext.facet#tag"}), do: :tag

  defp plain(_text, from, to) when from >= to, do: []
  defp plain(text, from, to), do: [binary_part(text, from, to - from)]

  @doc """
  The links, mentions and hashtags in a post, as Bluesky facets: each
  marks a span of the text by UTF-8 byte offsets, since Bluesky doesn't
  find them itself.

  `resolve_handle` turns a handle into its DID, or `nil` when there's no
  such account; a mention that doesn't resolve stays plain text. A hashtag
  that's only digits, or longer than 64 graphemes, isn't one.
  """
  @spec facets(String.t(), (String.t() -> String.t() | nil)) :: [map()]
  def facets(text, resolve_handle) do
    (links(text) ++ mentions(text, resolve_handle) ++ hashtags(text))
    |> Enum.sort_by(& &1["index"]["byteStart"])
  end

  defp links(text) do
    for [{start, length}] <- Regex.scan(@link, text, return: :index) do
      url = Regex.replace(@trailing_punctuation, binary_part(text, start, length), "")
      facet(start, byte_size(url), %{"$type" => "app.bsky.richtext.facet#link", "uri" => url})
    end
  end

  defp mentions(text, resolve_handle) do
    for [{start, length}, {handle_start, handle_length}] <-
          Regex.scan(@mention, text, return: :index),
        did = resolve_handle.(binary_part(text, handle_start, handle_length)),
        did != nil do
      facet(start, length, %{"$type" => "app.bsky.richtext.facet#mention", "did" => did})
    end
  end

  defp hashtags(text) do
    for [{start, _length}, {tag_start, tag_length}] <- Regex.scan(@hashtag, text, return: :index),
        tag = text |> binary_part(tag_start, tag_length) |> String.replace(~r/\p{P}+$/u, ""),
        tag?(tag) do
      facet(start, tag_start - start + byte_size(tag), %{
        "$type" => "app.bsky.richtext.facet#tag",
        "tag" => tag
      })
    end
  end

  defp tag?(tag),
    do: tag != "" and not String.match?(tag, ~r/^\d+$/) and String.length(tag) <= @tag_limit

  defp facet(start, length, feature),
    do: %{
      "index" => %{"byteStart" => start, "byteEnd" => start + length},
      "features" => [feature]
    }

  defp split_section(section) do
    section = String.trim(section)

    cond do
      section == "" ->
        []

      String.length(section) <= @limit ->
        [section]

      true ->
        {post, rest} = String.split_at(section, break_at(section))
        [String.trim(post) | split_section(rest)]
    end
  end

  # Where to cut a section longer than one post, in graphemes. Looks one
  # grapheme past the limit so a space right after a full post counts.
  defp break_at(section) do
    window = String.slice(section, 0, @limit + 1)

    sentence_break(window) || word_break(window) || @limit
  end

  defp sentence_break(window) do
    @sentence_end
    |> Regex.scan(window, return: :index)
    |> Enum.map(fn [{start, length}] -> graphemes_before(window, start + length) end)
    |> Enum.filter(&(&1 >= div(@limit, 2) and &1 <= @limit))
    |> List.last()
  end

  defp word_break(window) do
    ~r/\s/u
    |> Regex.scan(window, return: :index)
    |> Enum.map(fn [{start, _length}] -> graphemes_before(window, start) end)
    |> Enum.filter(&(&1 > 0 and &1 <= @limit))
    |> List.last()
  end

  defp graphemes_before(string, byte), do: string |> binary_part(0, byte) |> String.length()
end
