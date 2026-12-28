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

  describe "facets/2" do
    defp resolve("friend.example"), do: "did:plc:friend"
    defp resolve(_handle), do: nil

    defp spans(text) do
      for facet <- Bluesky.facets(text, &resolve/1) do
        %{"byteStart" => start, "byteEnd" => stop} = facet["index"]
        [feature] = facet["features"]
        {binary_part(text, start, stop - start), feature}
      end
    end

    test "marks links, by UTF-8 byte offsets, leaving out punctuation that ends a sentence" do
      assert spans("Café 🎉 see https://bf.lol/blog/x.") == [
               {"https://bf.lol/blog/x",
                %{"$type" => "app.bsky.richtext.facet#link", "uri" => "https://bf.lol/blog/x"}}
             ]
    end

    test "marks a mention that resolves, with its DID, and leaves one that doesn't" do
      assert spans("Thanks @friend.example and @nobody.example!") == [
               {"@friend.example",
                %{"$type" => "app.bsky.richtext.facet#mention", "did" => "did:plc:friend"}}
             ]
    end

    test "doesn't take an email address for a mention" do
      assert spans("Write to me@friend.example") == []
    end

    test "marks hashtags without their trailing punctuation" do
      assert spans("#elixir, and (#phoenix) #2026 #c3po.") == [
               {"#elixir", %{"$type" => "app.bsky.richtext.facet#tag", "tag" => "elixir"}},
               {"#c3po", %{"$type" => "app.bsky.richtext.facet#tag", "tag" => "c3po"}}
             ]
    end

    test "skips a hashtag longer than 64 graphemes" do
      assert spans("#" <> String.duplicate("a", 65)) == []
    end

    test "is empty for plain text" do
      assert Bluesky.facets("Just words.", &resolve/1) == []
    end
  end

  describe "card_index/2" do
    test "is the post that holds the card's link" do
      thread = ["One.", "See https://example.com/a here.", "Three."]
      assert Bluesky.card_index(thread, "https://example.com/a") == 1
    end

    test "is the last post when the link was left out of the text" do
      assert Bluesky.card_index(["One.", "Two."], "https://example.com/a") == 1
      assert Bluesky.card_index([], "https://example.com/a") == 0
    end
  end

  describe "handles/1" do
    test "lists each handle a post mentions once" do
      assert Bluesky.handles("@a.example and @b.example, then @a.example again") ==
               ["a.example", "b.example"]
    end
  end

  describe "segments/2" do
    test "splits a post into its facets and the plain text around them" do
      resolve = fn "friend.example" -> "did:plc:friend" end

      assert Bluesky.segments("Café, @friend.example: https://bf.lol. #elixir", resolve) == [
               "Café, ",
               {:mention, "@friend.example"},
               ": ",
               {:link, "https://bf.lol"},
               ". ",
               {:tag, "#elixir"}
             ]
    end

    test "marks a handle that doesn't resolve apart from a mention" do
      assert Bluesky.segments("Hi @nobody.example", fn _ -> nil end) ==
               ["Hi ", {:handle, "@nobody.example"}]
    end
  end
end
