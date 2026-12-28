defmodule BrilliantFantastic.Thoughts.Text.LinkedIn do
  @moduledoc """
  A Thought's text as LinkedIn gets it: one post of up to 3,000
  characters. See `BrilliantFantastic.Thoughts.Text` for what all places
  share.

  LinkedIn reads a post's text in its own markup, the "little text
  format", where characters such as `#`, `@` and `(` have meanings.
  `commentary/2` escapes them, and writes `#hashtags` in the form LinkedIn
  links.
  """

  alias BrilliantFantastic.Thoughts.Text

  @limit 3000
  # Characters the little text format reserves; a literal one is
  # escaped with a backslash.
  @reserved ~r/[\\|{}@\[\]()<>#*_~]/u
  # A hashtag starts a word and holds letters, digits and underscores,
  # with at least one letter.
  @hashtag ~r/(?<=^|\s)[#＃]([\p{L}\p{N}_]*\p{L}[\p{L}\p{N}_]*)/u

  @doc "The most characters a post holds."
  @spec limit() :: pos_integer()
  def limit, do: @limit

  @doc """
  The text as one post: the card's link left out, and `---`
  lines turned into paragraph breaks.
  """
  @spec post(String.t(), String.t() | nil) :: String.t()
  def post(text, card_url) do
    text |> Text.without_card_link(card_url) |> Text.paragraphs() |> Enum.join("\n\n")
  end

  @doc """
  The post as it's sent to LinkedIn: `post/2` with the little text
  format's reserved characters escaped, and each hashtag written as
  `{hashtag|\\#|tag}`.
  """
  @spec commentary(String.t(), String.t() | nil) :: String.t()
  def commentary(text, card_url) do
    post = post(text, card_url)

    {parts, rest} =
      @hashtag
      |> Regex.scan(post, return: :index)
      |> Enum.reduce({[], 0}, fn [{start, length}, {tag_start, tag_length}], {acc, from} ->
        tag = binary_part(post, tag_start, tag_length)
        before = escape(binary_part(post, from, start - from))
        {[acc, before, "{hashtag|\\#|", escape(tag), "}"], start + length}
      end)

    IO.iodata_to_binary([parts, escape(binary_part(post, rest, byte_size(post) - rest))])
  end

  defp escape(text), do: Regex.replace(@reserved, text, "\\\\\\0")
end
