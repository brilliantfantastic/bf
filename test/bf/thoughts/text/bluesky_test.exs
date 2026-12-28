defmodule BrilliantFantastic.Thoughts.Text.BlueskyTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Thoughts.Text.Bluesky

  describe "thread/2" do
    test "keeps a short Thought as one post" do
      assert Bluesky.thread("  Hello there.  ", nil) == ["Hello there."]
    end

    test "is empty for blank text" do
      assert Bluesky.thread(" \n ", nil) == []
    end

    test "starts a new post at a --- line" do
      text = "First post.\n---\nSecond post.\n  ---  \nThird."
      assert Bluesky.thread(text, nil) == ["First post.", "Second post.", "Third."]
    end

    test "splits a long Thought at the last sentence end, keeping posts within 300" do
      first = String.duplicate("word ", 40) <> "ends here."
      second = String.duplicate("more ", 30) <> "and done."
      text = first <> " " <> second

      assert [^first, ^second] = Bluesky.thread(text, nil)
    end

    test "splits at a space when no sentence ends late enough" do
      text = "Short. " <> String.duplicate("word ", 80)
      [post | rest] = Bluesky.thread(text, nil)

      assert String.length(post) <= 300
      assert String.ends_with?(post, "word")
      assert Enum.join([post | rest], " ") == String.trim(text)
    end

    test "cuts a word longer than a post where the post is full" do
      [post, rest] = Bluesky.thread(String.duplicate("a", 350), nil)

      assert String.length(post) == 300
      assert String.length(rest) == 50
    end

    test "counts graphemes, not bytes" do
      text = String.duplicate("👋🏽", 300)
      assert [post] = Bluesky.thread(text, nil)
      assert String.length(post) == 300
    end

    test "leaves out a trailing link the card stands in for" do
      text = "Read this https://example.com/post"
      assert Bluesky.thread(text, "https://example.com/post") == ["Read this"]
      assert Bluesky.thread(text, nil) == [text]
    end
  end
end
