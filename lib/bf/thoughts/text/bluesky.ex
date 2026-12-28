defmodule BrilliantFantastic.Thoughts.Text.Bluesky do
  @moduledoc """
  A Thought's text as Bluesky gets it: a thread of posts of up to 300
  graphemes each. See `BrilliantFantastic.Thoughts.Text` for what all
  places share.
  """

  alias BrilliantFantastic.Thoughts.Text

  @limit 300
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
