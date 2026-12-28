defmodule BrilliantFantastic.Thoughts.TextTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Thoughts.Text

  test "card_link/1 is the last link, without the punctuation after it" do
    assert Text.card_link("See https://a.com and (https://b.com/x).") == "https://b.com/x"
    assert Text.card_link("No links here") == nil
  end

  test "card_link/1 keeps a closing bracket that closes one opened in the link" do
    assert Text.card_link("Read https://en.wikipedia.org/wiki/Elixir_(programming_language)") ==
             "https://en.wikipedia.org/wiki/Elixir_(programming_language)"

    assert Text.card_link("(See https://en.wikipedia.org/wiki/Elixir_(lang)).") ==
             "https://en.wikipedia.org/wiki/Elixir_(lang)"
  end

  test "linkify/1 leaves the punctuation that ends a sentence out of a link" do
    assert Text.linkify("See https://a.com/x, or (https://b.com).") ==
             ["See ", {:link, "https://a.com/x"}, ", or (", {:link, "https://b.com"}, ")."]
  end

  test "without_card_link/2 drops the card's link, and the punctuation after it, from the end" do
    assert Text.without_card_link("Read this: https://a.com/x.", "https://a.com/x") ==
             "Read this:"

    assert Text.without_card_link("https://a.com/x is good.", "https://a.com/x") ==
             "https://a.com/x is good."
  end

  test "paragraphs/1 splits at blank lines and --- lines" do
    assert Text.paragraphs("One\nline\n\nTwo\n---\nThree") == ["One\nline", "Two", "Three"]
  end
end
