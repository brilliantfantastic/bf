defmodule BrilliantFantastic.Thoughts.Text do
  @moduledoc """
  A Thought's text as each place shows it.

  An admin writes one text for every platform. A line holding only `---`
  forces a new post in the Bluesky thread; elsewhere it's a paragraph
  break. When the text ends with the link its card previews, the card
  stands in for that link, on the site and in every Echo.
  """

  @bluesky_limit 300
  @linkedin_limit 3000

  @link ~r{https?://[^\s]+}
  @break_line ~r/^[ \t]*---[ \t]*$/m
  # A sentence ends with . ! ? or …, maybe followed by closing quotes or
  # brackets, then a space. A blank line ends one too.
  @sentence_end ~r/[.!?…]["'”’)\]]*(?=\s)|\n[ \t]*\n/u

  @doc "The most graphemes a Bluesky post holds."
  def bluesky_limit, do: @bluesky_limit

  @doc "The most characters a LinkedIn post holds."
  def linkedin_limit, do: @linkedin_limit

  @doc """
  Splits text into links and the text around them: `{:link, url}` for
  each link, plain strings for the rest.
  """
  @spec linkify(String.t()) :: [String.t() | {:link, String.t()}]
  def linkify(text) do
    @link
    |> Regex.split(text, include_captures: true, trim: true)
    |> Enum.map(fn part ->
      if String.starts_with?(part, ["http://", "https://"]), do: {:link, part}, else: part
    end)
  end

  @doc """
  The link a Thought's card previews: the last one in the text, without
  punctuation that ends the sentence around it. `nil` when there's none.
  """
  @spec card_link(String.t()) :: String.t() | nil
  def card_link(text) do
    case Regex.scan(@link, text) do
      [] -> nil
      links -> Regex.replace(~r/[.,;:!?)\]}"'”’]+$/u, links |> List.last() |> hd(), "")
    end
  end

  @doc """
  The text without its last link, when that link is the one the card
  previews (same site). Otherwise the text as it is.
  """
  @spec without_card_link(String.t(), String.t() | nil) :: String.t()
  def without_card_link(text, nil), do: text

  def without_card_link(text, card_url) do
    case text |> String.trim_trailing() |> linkify() |> Enum.reverse() do
      [{:link, url} | rest] ->
        if site(url) == site(card_url),
          do: rest |> Enum.reverse() |> join() |> String.trim_trailing(),
          else: text

      _ ->
        text
    end
  end

  @doc """
  Paragraphs, split at blank lines and at `---` lines. Lines inside a
  paragraph keep their line breaks.
  """
  @spec paragraphs(String.t()) :: [String.t()]
  def paragraphs(text) do
    text
    |> String.split(@break_line)
    |> Enum.flat_map(&String.split(&1, ~r/\n\s*\n/))
    |> Enum.map(&String.trim(&1, "\n"))
    |> Enum.reject(&(String.trim(&1) == ""))
  end

  @doc """
  The text as one post, for LinkedIn: the card's link left out, and `---`
  lines turned into paragraph breaks.
  """
  @spec single_post(String.t(), String.t() | nil) :: String.t()
  def single_post(text, card_url) do
    text |> without_card_link(card_url) |> paragraphs() |> Enum.join("\n\n")
  end

  @doc """
  The text as a Bluesky thread, one string per post. The card's link is
  left out, a `---` line starts a new post, and any part longer than 300
  graphemes splits at the last sentence end that leaves the post at least
  half full, or else at the last space. A word longer than a whole post is
  cut where the post is full.
  """
  @spec bluesky_thread(String.t(), String.t() | nil) :: [String.t()]
  def bluesky_thread(text, card_url) do
    text
    |> without_card_link(card_url)
    |> String.split(@break_line)
    |> Enum.flat_map(&split_section/1)
  end

  defp split_section(section) do
    section = String.trim(section)

    cond do
      section == "" ->
        []

      String.length(section) <= @bluesky_limit ->
        [section]

      true ->
        {post, rest} = String.split_at(section, break_at(section))
        [String.trim(post) | split_section(rest)]
    end
  end

  # Where to cut a section longer than one post, in graphemes. Looks one
  # grapheme past the limit so a space right after a full post counts.
  defp break_at(section) do
    window = String.slice(section, 0, @bluesky_limit + 1)

    sentence_break(window) || word_break(window) || @bluesky_limit
  end

  defp sentence_break(window) do
    @sentence_end
    |> Regex.scan(window, return: :index)
    |> Enum.map(fn [{start, length}] -> graphemes_before(window, start + length) end)
    |> Enum.filter(&(&1 >= div(@bluesky_limit, 2) and &1 <= @bluesky_limit))
    |> List.last()
  end

  defp word_break(window) do
    ~r/\s/u
    |> Regex.scan(window, return: :index)
    |> Enum.map(fn [{start, _length}] -> graphemes_before(window, start) end)
    |> Enum.filter(&(&1 > 0 and &1 <= @bluesky_limit))
    |> List.last()
  end

  defp graphemes_before(string, byte), do: string |> binary_part(0, byte) |> String.length()

  defp join(parts) do
    Enum.map_join(parts, fn
      {:link, url} -> url
      text -> text
    end)
  end

  @doc "A link's site, as people would say it: youtube.com, open.spotify.com."
  @spec site(String.t()) :: String.t()
  def site(url),
    do:
      url
      |> URI.parse()
      |> Map.get(:host, "")
      |> to_string()
      |> String.replace(~r/^(www|m)\./, "")
end
