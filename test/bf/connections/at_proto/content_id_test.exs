defmodule BrilliantFantastic.Connections.AtProto.ContentIdTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Connections.AtProto.ContentId

  # Real public posts and the CIDs Bluesky gave them: a reply, a link card
  # with an image and facets, and an image post.
  @records "test/fixtures/bluesky/records.json" |> File.read!() |> Jason.decode!()

  test "of/1 matches the CIDs Bluesky gives real posts" do
    for %{"cid" => cid, "record" => record} <- @records do
      assert ContentId.of(record) == cid
    end
  end

  test "encode/1 sorts map keys by length, then bytewise" do
    assert ContentId.encode(%{"bb" => 1, "a" => 2, "c" => 3}) ==
             <<0xA3, 0x61, "a", 2, 0x61, "c", 3, 0x62, "bb", 1>>
  end

  test "encode/1 writes integers in the fewest bytes" do
    assert ContentId.encode(23) == <<23>>
    assert ContentId.encode(24) == <<0x18, 24>>
    assert ContentId.encode(1000) == <<0x19, 1000::16>>
    assert ContentId.encode(-1) == <<0x20>>
  end

  test "encode/1 writes a $link as a tag 42 CID" do
    link = "bafkreie76hdtxuy4lxskdegw6j7esffjhjwvfrclyxerjua4fbxjqtoliu"
    bytes = Base.decode32!(String.trim_leading(link, "b"), case: :lower, padding: false)

    assert <<0xD8, 42, 0x58, size, 0, rest::binary>> = ContentId.encode(%{"$link" => link})
    assert size == byte_size(bytes) + 1
    assert rest == bytes
  end
end
