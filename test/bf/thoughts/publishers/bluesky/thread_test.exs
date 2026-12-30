defmodule BrilliantFantastic.Thoughts.Publishers.Bluesky.ThreadTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Connections.AtProto.ContentId
  alias BrilliantFantastic.Thoughts.LinkCard
  alias BrilliantFantastic.Thoughts.Publishers.Bluesky.Thread

  @opts [
    did: "did:plc:jamie",
    handle: "bf.lol",
    resolve_handle: &__MODULE__.resolve/1,
    time: ~U[2026-12-27 20:00:00.123456Z]
  ]

  def resolve(_handle), do: nil

  test "build/2 makes a post per text, each replying to the one above under the first" do
    [first, second, third] = Thread.build(["One.", "Two.", "Three."], @opts)

    assert first.uri == "at://did:plc:jamie/app.bsky.feed.post/#{first.key}"
    assert first.url == "https://bsky.app/profile/bf.lol/post/#{first.key}"
    refute Map.has_key?(first.record, "reply")

    assert second.record["reply"] == %{
             "root" => %{"uri" => first.uri, "cid" => first.cid},
             "parent" => %{"uri" => first.uri, "cid" => first.cid}
           }

    assert third.record["reply"] == %{
             "root" => %{"uri" => first.uri, "cid" => first.cid},
             "parent" => %{"uri" => second.uri, "cid" => second.cid}
           }
  end

  test "build/2 with :reply_to continues another thread: the first post replies to it" do
    root = %{"uri" => "at://did:plc:jamie/app.bsky.feed.post/root", "cid" => "bafyroot"}
    parent = %{"uri" => "at://did:plc:jamie/app.bsky.feed.post/last", "cid" => "bafylast"}

    [first, second] =
      Thread.build(["One.", "Two."], @opts ++ [reply_to: %{"root" => root, "parent" => parent}])

    assert first.record["reply"] == %{"root" => root, "parent" => parent}

    assert second.record["reply"] == %{
             "root" => root,
             "parent" => %{"uri" => first.uri, "cid" => first.cid}
           }
  end

  test "build/2 gives each post its key, CID, and a createdAt a millisecond after the last" do
    parts = Thread.build(["One.", "Two."], @opts)

    assert Enum.map(parts, & &1.record["createdAt"]) ==
             ["2026-12-27T20:00:00.123Z", "2026-12-27T20:00:00.124Z"]

    assert Enum.sort(Enum.map(parts, & &1.key)) == Enum.map(parts, & &1.key)

    for part <- parts do
      assert part.cid == ContentId.of(part.record)
      assert part.record["$type"] == "app.bsky.feed.post"
      assert part.record["langs"] == ["en"]
    end
  end

  test "build/2 puts the embed on the last post only" do
    card = %LinkCard{url: "https://example.com", title: "Example", description: "A site"}
    embed = Thread.external_embed(card, nil)

    [first, last] = Thread.build(["One.", "Two."], Keyword.put(@opts, :embed, embed))

    refute Map.has_key?(first.record, "embed")

    assert last.record["embed"] == %{
             "$type" => "app.bsky.embed.external",
             "external" => %{
               "uri" => "https://example.com",
               "title" => "Example",
               "description" => "A site"
             }
           }
  end

  test "build/2 puts the embed on the post :embed_index names" do
    embed = Thread.external_embed(%LinkCard{url: "https://example.com"}, nil)
    opts = Keyword.merge(@opts, embed: embed, embed_index: 0)

    [first, last] = Thread.build(["One https://example.com.", "Two."], opts)

    assert first.record["embed"] == embed
    refute Map.has_key?(last.record, "embed")
  end

  test "build/2 still makes one post when the text is only the card's link" do
    embed = Thread.external_embed(%LinkCard{url: "https://example.com"}, nil)

    assert [%{record: %{"text" => "", "embed" => ^embed}}] =
             Thread.build([], Keyword.put(@opts, :embed, embed))
  end

  test "external_embed/2 adds the image's blob as its thumb" do
    blob = %{"$type" => "blob", "ref" => %{"$link" => "bafkrei"}, "mimeType" => "image/webp"}
    embed = Thread.external_embed(%LinkCard{url: "https://example.com"}, blob)

    assert embed["external"]["thumb"] == blob
  end

  test "writes/1 creates each post under its own key" do
    [part] = Thread.build(["One."], @opts)

    assert Thread.writes([part]) == [
             %{
               "$type" => "com.atproto.repo.applyWrites#create",
               "collection" => "app.bsky.feed.post",
               "rkey" => part.key,
               "value" => part.record
             }
           ]
  end
end
