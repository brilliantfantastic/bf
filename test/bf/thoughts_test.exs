defmodule BrilliantFantastic.ThoughtsTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Thoughts

  test "list/0 is newest first" do
    numbers = Enum.map(Thoughts.list(), & &1.number)
    assert numbers == Enum.sort(numbers, :desc)
  end

  test "chain/1 gives the same whole chain, oldest first, from any Thought in it" do
    for chain <- Thoughts.chains(), thought <- chain do
      assert Thoughts.chain(thought) == chain
    end

    assert Enum.any?(Thoughts.chains(), &(length(&1) > 1))
  end

  test "chains/0 holds every Thought once" do
    numbers = Thoughts.chains() |> List.flatten() |> Enum.map(& &1.number)
    assert Enum.sort(numbers) == Enum.sort(Enum.map(Thoughts.list(), & &1.number))
  end

  test "newer/1 and older/1 step through Thoughts in order" do
    [newest, second | _] = Thoughts.list()
    assert Thoughts.older(newest) == second
    assert Thoughts.newer(second) == newest
    assert Thoughts.newer(newest) == nil
  end
end
