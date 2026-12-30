defmodule BrilliantFantastic.Thoughts.Text.LinkedInTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Thoughts.Text.LinkedIn

  test "post/2 turns --- lines into paragraph breaks and drops the card's link" do
    text = "One.\n---\nTwo. https://www.example.com/x"
    assert LinkedIn.post(text, "https://example.com/x") == "One.\n\nTwo."
  end

  test "comment/2 keeps every link, turns --- lines into paragraph breaks, and links back" do
    assert LinkedIn.comment("See https://example.com\n---\nMore.", nil) ==
             "See https://example.com\n\nMore."

    assert LinkedIn.comment("Photos.", "https://bf.lol/thoughts/9") ==
             "Photos.\n\nhttps://bf.lol/thoughts/9"
  end

  describe "commentary/2" do
    test "escapes the characters LinkedIn reserves" do
      assert LinkedIn.commentary(~S"a|b{c}d@e[f]g(h)i<j>k#1 \ *x* _y_ ~z~", nil) ==
               ~S"a\|b\{c\}d\@e\[f\]g\(h\)i\<j\>k\#1 \\ \*x\* \_y\_ \~z\~"
    end

    test "writes hashtags as LinkedIn's hashtag template" do
      assert LinkedIn.commentary("#elixir and #phoenix_lv, not a#tag or #2026.", nil) ==
               ~S"{hashtag|\#|elixir} and {hashtag|\#|phoenix\_lv}, not a\#tag or \#2026."
    end

    test "percent-encodes brackets in links, since LinkedIn ends a link at an escaped one" do
      assert LinkedIn.commentary(
               "Reading https://en.wikipedia.org/wiki/Elixir_(lang) today.",
               nil
             ) ==
               ~S"Reading https://en.wikipedia.org/wiki/Elixir\_%28lang%29 today."
    end

    test "leaves the punctuation that ends a sentence out of a link" do
      assert LinkedIn.commentary(
               "(See https://example.com/a_b.) Or https://example.com/(x)).",
               nil
             ) ==
               ~S"\(See https://example.com/a\_b.\) Or https://example.com/%28x%29\)."
    end

    test "starts from the post, without the card's link" do
      assert LinkedIn.commentary(
               "Read #this\n---\nhttps://example.com/x",
               "https://example.com/x"
             ) ==
               ~S"Read {hashtag|\#|this}"
    end
  end
end
