defmodule BrilliantFantastic.Thoughts.TextTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Thoughts.Text

  test "card_link/1 is the last link, without the punctuation after it" do
    assert Text.card_link("See https://a.com and (https://b.com/x).") == "https://b.com/x"
    assert Text.card_link("No links here") == nil
  end

  test "paragraphs/1 splits at blank lines and --- lines" do
    assert Text.paragraphs("One\nline\n\nTwo\n---\nThree") == ["One\nline", "Two", "Three"]
  end
end
