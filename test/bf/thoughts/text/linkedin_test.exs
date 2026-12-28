defmodule BrilliantFantastic.Thoughts.Text.LinkedInTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Thoughts.Text.LinkedIn

  test "post/2 turns --- lines into paragraph breaks and drops the card's link" do
    text = "One.\n---\nTwo. https://www.example.com/x"
    assert LinkedIn.post(text, "https://example.com/x") == "One.\n\nTwo."
  end
end
