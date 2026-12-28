defmodule BrilliantFantastic.Connections.Bluesky.TidTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Connections.Bluesky.Tid

  test "generate/2 makes 13-character keys in increasing order" do
    keys = Tid.generate(5, ~U[2026-12-27 20:00:00Z])

    assert length(Enum.uniq(keys)) == 5
    assert Enum.sort(keys) == keys

    for key <- keys do
      assert key =~ ~r/^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/
    end
  end

  test "encode/2 puts the timestamp before the clock ID" do
    assert Tid.encode(0, 0) == "2222222222222"
    assert Tid.encode(0, 1) == "2222222222223"
    assert Tid.encode(1, 0) < Tid.encode(2, 0)
    assert Tid.encode(1, 1023) < Tid.encode(2, 0)
  end
end
