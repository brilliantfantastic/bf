defmodule BrilliantFantastic.ThoughtsTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Thoughts

  test "list/0 is newest first" do
    numbers = Enum.map(Thoughts.list(), & &1.number)
    assert numbers == Enum.sort(numbers, :desc)
  end

  test "chain/1 gives the whole chain, oldest first, from any Thought in it" do
    for number <- [43, 45, 47] do
      assert Thoughts.get(number) |> Thoughts.chain() |> Enum.map(& &1.number) == [43, 45, 47]
    end
  end

  test "chains/0 lists each chain once, by its newest Thought" do
    chains = Thoughts.chains()
    assert Enum.map(chains, &List.last(&1).number) |> Enum.take(3) == [48, 47, 46]
    assert Enum.count(chains, &(hd(&1).number == 43)) == 1
  end

  test "newer/1 and older/1 step through Thoughts by number" do
    thought = Thoughts.get(45)
    assert Thoughts.newer(thought).number == 46
    assert Thoughts.older(thought).number == 44
  end
end
