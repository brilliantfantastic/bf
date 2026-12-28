defmodule BrilliantFantastic.Thoughts.TextTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Thoughts.Text

  describe "bluesky_thread/2" do
    test "keeps a short Thought as one post" do
      assert Text.bluesky_thread("  Hello there.  ", nil) == ["Hello there."]
    end

    test "is empty for blank text" do
      assert Text.bluesky_thread(" \n ", nil) == []
    end

    test "starts a new post at a --- line" do
      text = "First post.\n---\nSecond post.\n  ---  \nThird."
      assert Text.bluesky_thread(text, nil) == ["First post.", "Second post.", "Third."]
    end

    test "splits a long Thought at the last sentence end, keeping posts within 300" do
      first = String.duplicate("word ", 40) <> "ends here."
      second = String.duplicate("more ", 30) <> "and done."
      text = first <> " " <> second

      assert [^first, ^second] = Text.bluesky_thread(text, nil)
    end

    test "splits at a space when no sentence ends late enough" do
      text = "Short. " <> String.duplicate("word ", 80)
      [post | rest] = Text.bluesky_thread(text, nil)

      assert String.length(post) <= 300
      assert String.ends_with?(post, "word")
      assert Enum.join([post | rest], " ") == String.trim(text)
    end

    test "cuts a word longer than a post where the post is full" do
      [post, rest] = Text.bluesky_thread(String.duplicate("a", 350), nil)

      assert String.length(post) == 300
      assert String.length(rest) == 50
    end

    test "counts graphemes, not bytes" do
      text = String.duplicate("👋🏽", 300)
      assert [post] = Text.bluesky_thread(text, nil)
      assert String.length(post) == 300
    end

    test "leaves out a trailing link the card stands in for" do
      text = "Read this https://example.com/post"
      assert Text.bluesky_thread(text, "https://example.com/post") == ["Read this"]
      assert Text.bluesky_thread(text, nil) == [text]
    end
  end

  test "single_post/2 turns --- lines into paragraph breaks and drops the card's link" do
    text = "One.\n---\nTwo. https://www.example.com/x"
    assert Text.single_post(text, "https://example.com/x") == "One.\n\nTwo."
  end

  test "card_link/1 is the last link, without the punctuation after it" do
    assert Text.card_link("See https://a.com and (https://b.com/x).") == "https://b.com/x"
    assert Text.card_link("No links here") == nil
  end

  test "paragraphs/1 splits at blank lines and --- lines" do
    assert Text.paragraphs("One\nline\n\nTwo\n---\nThree") == ["One\nline", "Two", "Three"]
  end
end
