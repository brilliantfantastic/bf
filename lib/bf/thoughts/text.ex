defmodule BrilliantFantastic.Thoughts.Text do
  @moduledoc """
  A Thought's text, and what every place that shows it shares.

  An admin writes one text for every platform. A line holding only `---`
  marks a break: a new post in the Bluesky thread, a paragraph break
  elsewhere. When the text ends with the link its card previews, the card
  stands in for that link, on the site and in every Echo.

  Each platform's own rules live in its module: `Text.Bluesky` and
  `Text.LinkedIn`.
  """

  @link ~r{https?://[^\s]+}
  @break_line ~r/^[ \t]*---[ \t]*$/m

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

  @doc "The text split at its `---` lines."
  @spec sections(String.t()) :: [String.t()]
  def sections(text), do: String.split(text, @break_line)

  @doc """
  Paragraphs, split at blank lines and at `---` lines. Lines inside a
  paragraph keep their line breaks.
  """
  @spec paragraphs(String.t()) :: [String.t()]
  def paragraphs(text) do
    text
    |> sections()
    |> Enum.flat_map(&String.split(&1, ~r/\n\s*\n/))
    |> Enum.map(&String.trim(&1, "\n"))
    |> Enum.reject(&(String.trim(&1) == ""))
  end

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
