defmodule BrilliantFantastic.Thoughts.Text.LinkedIn do
  @moduledoc """
  A Thought's text as LinkedIn gets it: one post of up to 3,000
  characters. See `BrilliantFantastic.Thoughts.Text` for what all places
  share.

  LinkedIn reads a post's text in its own markup, the "little text
  format", where characters such as `#`, `@` and `(` have meanings.
  `commentary/2` escapes them, and writes `#hashtags` in the form LinkedIn
  links.

  A follow-up's post ends by linking back to the post it follows. Once
  LinkedIn allows comments, it's a comment on the first post of its chain
  instead (see `comment/2`): plain text, up to 1,250 characters, with no
  photos or card.
  """

  alias BrilliantFantastic.Thoughts.Text

  @limit 3000
  @comment_limit 1250
  # Characters the little text format reserves; a literal one is
  # escaped with a backslash.
  @reserved ~r/[\\|{}@\[\]()<>#*_~]/u
  # LinkedIn ends a link at an escaped bracket, so in links these are
  # percent-encoded instead. The link still goes to the same page.
  @encoded_in_links ~r/[()\[\]{}|<>]/
  # A hashtag starts a word and holds letters, digits and underscores,
  # with at least one letter.
  @hashtag ~r/(?<=^|\s)[#＃]([\p{L}\p{N}_]*\p{L}[\p{L}\p{N}_]*)/u

  @doc "The most characters a post holds."
  @spec limit() :: pos_integer()
  def limit, do: @limit

  @doc "The most characters a comment holds."
  @spec comment_limit() :: pos_integer()
  def comment_limit, do: @comment_limit

  @doc """
  The text as a comment: every link kept, since a comment has no card,
  and `---` lines turned into paragraph breaks. `link_back` is the
  Thought's address, added when the comment leaves its photos out.
  """
  @spec comment(String.t(), String.t() | nil) :: String.t()
  def comment(text, link_back) do
    [post(text, nil), link_back] |> Enum.reject(&(&1 in [nil, ""])) |> Enum.join("\n\n")
  end

  @doc """
  The text as one post: the card's link left out, and `---`
  lines turned into paragraph breaks. A follow-up ends with a line
  linking to the post it follows, `follows_url`.
  """
  @spec post(String.t(), String.t() | nil, String.t() | nil) :: String.t()
  def post(text, card_url, follows_url \\ nil) do
    paragraphs = text |> Text.without_card_link(card_url) |> Text.paragraphs()
    follow = if follows_url, do: ["Following up on: " <> follows_url], else: []

    Enum.join(paragraphs ++ follow, "\n\n")
  end

  @doc """
  The post as it's sent to LinkedIn: `post/2` with the little text
  format's reserved characters escaped, and each hashtag written as
  `{hashtag|\\#|tag}`. In links, brackets are percent-encoded rather than
  escaped, since LinkedIn ends a link at an escaped one.
  """
  @spec commentary(String.t(), String.t() | nil, String.t() | nil) :: String.t()
  def commentary(text, card_url, follows_url \\ nil) do
    text
    |> post(card_url, follows_url)
    |> Text.linkify()
    |> Enum.map_join(fn
      {:link, url} ->
        link(url)

      text ->
        escape_text(text)
    end)
  end

  defp escape_text(text) do
    {parts, rest} =
      @hashtag
      |> Regex.scan(text, return: :index)
      |> Enum.reduce({[], 0}, fn [{start, length}, {tag_start, tag_length}], {acc, from} ->
        tag = binary_part(text, tag_start, tag_length)
        before = escape(binary_part(text, from, start - from))
        {[acc, before, "{hashtag|\\#|", escape(tag), "}"], start + length}
      end)

    IO.iodata_to_binary([parts, escape(binary_part(text, rest, byte_size(text) - rest))])
  end

  defp link(url) do
    @encoded_in_links
    |> Regex.replace(url, fn char -> "%" <> Base.encode16(char) end)
    |> escape()
  end

  defp escape(text), do: Regex.replace(@reserved, text, "\\\\\\0")
end
