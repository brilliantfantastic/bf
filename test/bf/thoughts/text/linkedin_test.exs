defmodule BrilliantFantastic.Thoughts.Text.LinkedInTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Thoughts.Text.LinkedIn

  test "post/2 turns --- lines into paragraph breaks and drops the card's link" do
    text = "One.\n---\nTwo. https://www.example.com/x"
    assert LinkedIn.post(text, "https://example.com/x") == "One.\n\nTwo."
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

    test "starts from the post, without the card's link" do
      assert LinkedIn.commentary(
               "Read #this\n---\nhttps://example.com/x",
               "https://example.com/x"
             ) ==
               ~S"Read {hashtag|\#|this}"
    end
  end
end
