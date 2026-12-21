defmodule BrilliantFantastic.ThoughtsTest do
  use BrilliantFantastic.DataCase, async: true

  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Thoughts

  setup do
    %{stream: stream_fixture()}
  end

  test "a follow-up knows the Thought it follows", %{stream: %{chain: [first, second, _]}} do
    assert Thoughts.get_by_number(second.number).follows.id == first.id
  end

  test "list/0 is newest first" do
    numbers = Enum.map(Thoughts.list(), & &1.number)
    assert numbers == Enum.sort(numbers, :desc)
  end

  test "chain/1 gives the same whole chain, oldest first, from any Thought in it" do
    chains = Thoughts.chains(Thoughts.list())
    assert Enum.any?(chains, &(length(&1) > 1))

    for chain <- chains, thought <- chain do
      assert Enum.map(Thoughts.chain(thought), & &1.number) == Enum.map(chain, & &1.number)
    end
  end

  test "chains/1 holds every Thought once, newest chain first" do
    thoughts = Thoughts.list()
    chains = Thoughts.chains(thoughts)
    numbers = chains |> List.flatten() |> Enum.map(& &1.number)
    assert Enum.sort(numbers) == Enum.sort(Enum.map(thoughts, & &1.number))

    newest = Enum.map(chains, &List.last(&1).number)
    assert newest == Enum.sort(newest, :desc)
  end

  test "newer/1 and older/1 step through Thoughts in order" do
    [newest, second | _] = Thoughts.list()
    assert Thoughts.older(newest).number == second.number
    assert Thoughts.newer(second).number == newest.number
    assert Thoughts.newer(newest) == nil
  end
end
