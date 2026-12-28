defmodule BrilliantFantastic.Thoughts.Text.LinkedIn do
  @moduledoc """
  A Thought's text as LinkedIn gets it: one post of up to 3,000
  characters. See `BrilliantFantastic.Thoughts.Text` for what all places
  share.
  """

  alias BrilliantFantastic.Thoughts.Text

  @limit 3000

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
end
