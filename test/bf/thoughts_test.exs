defmodule BrilliantFantastic.ThoughtsTest do
  use BrilliantFantastic.DataCase, async: true

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{Backfill, Echo, Thought}

  setup do
    {:ok, _count} = Thoughts.import_backfill()
    :ok
  end

  describe "import_backfill/0" do
    test "loads every backfilled Thought with its media, previews and Echo" do
      assert Repo.aggregate(Thought, :count) == length(Backfill.all())
      assert Repo.aggregate(Echo, :count) == length(Backfill.all())

      thought = Enum.find(Thoughts.list(), & &1.quote)
      assert thought.quote.avatar_key =~ "thoughts/avatars/"
      assert %DateTime{} = thought.quote.published_at
      assert Enum.any?(Thoughts.list(), &(&1.link_card && &1.link_card.image_key))
      assert Enum.any?(Thoughts.list(), &(&1.video && &1.video.poster_key))
    end

    test "links follow-ups to the Thoughts they follow" do
      follow_ups = Enum.filter(Backfill.all(), & &1[:follows])
      assert follow_ups != []

      for %{number: number, follows: follows} <- follow_ups do
        assert Thoughts.get_by_number(number).follows.number == follows
      end
    end

    test "can run again without duplicating anything" do
      assert {:ok, count} = Thoughts.import_backfill()
      assert Repo.aggregate(Thought, :count) == count
      assert Repo.aggregate(Echo, :count) == count
    end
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
