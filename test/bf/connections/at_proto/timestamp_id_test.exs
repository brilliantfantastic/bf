defmodule BrilliantFantastic.Connections.AtProto.TimestampIdTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Connections.AtProto.TimestampId

  test "generate/2 makes 13-character keys in increasing order" do
    keys = TimestampId.generate(5, ~U[2026-12-27 20:00:00Z])

    assert length(Enum.uniq(keys)) == 5
    assert Enum.sort(keys) == keys

    for key <- keys do
      assert key =~ ~r/^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/
    end
  end

  test "encode/2 puts the timestamp before the clock ID" do
    assert TimestampId.encode(0, 0) == "2222222222222"
    assert TimestampId.encode(0, 1) == "2222222222223"
    assert TimestampId.encode(1, 0) < TimestampId.encode(2, 0)
    assert TimestampId.encode(1, 1023) < TimestampId.encode(2, 0)
  end
end
