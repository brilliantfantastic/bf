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
  # LinkedIn ends a link at an escaped bracket, so in links these are
  # percent-encoded instead. The link still goes to the same page.
  @encoded_in_links ~r/[()\[\]{}|<>]/
  # A hashtag starts a word and holds letters, digits and underscores,
  # with at least one letter.
  @hashtag ~r/(?<=^|\s)[#＃]([\p{L}\p{N}_]*\p{L}[\p{L}\p{N}_]*)/u
  @closing %{")" => "(", "]" => "[", "}" => "{"}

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
  `{hashtag|\\#|tag}`. In links, brackets are percent-encoded rather than
  escaped, since LinkedIn ends a link at an escaped one.
  """
  @spec commentary(String.t(), String.t() | nil) :: String.t()
  def commentary(text, card_url) do
    text
    |> post(card_url)
    |> Text.linkify()
    |> Enum.map_join(fn
      {:link, link} ->
        {url, trailing} = split_trailing(link)
        link(url) <> escape_text(trailing)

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

  # Splits off the punctuation that ends the sentence around a link. A
  # closing bracket stays when it closes one opened in the link, as in
  # https://en.wikipedia.org/wiki/Elixir_(programming_language).
  defp split_trailing(link, trailing \\ "") do
    {rest, last} = String.split_at(link, -1)

    cond do
      last in ~w(. , ; : ! ? " ' ” ’) ->
        split_trailing(rest, last <> trailing)

      Map.has_key?(@closing, last) and not closes_one?(rest, last) ->
        split_trailing(rest, last <> trailing)

      true ->
        {link, trailing}
    end
  end

  defp closes_one?(rest, closing) do
    opening = @closing[closing]
    count(rest, opening) > count(rest, closing)
  end

  defp count(string, char), do: length(String.split(string, char)) - 1

  defp escape(text), do: Regex.replace(@reserved, text, "\\\\\\0")
end
