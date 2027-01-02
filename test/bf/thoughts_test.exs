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

  test "admin_chains/1 groups each chain whole, and a deleted Thought stands alone",
       %{stream: %{chain: [first, second, third]}} do
    second
    |> Ecto.Changeset.change(deleted_at: DateTime.utc_now(:second))
    |> BrilliantFantastic.Repo.update!()

    chains = Thoughts.admin_chains(Thoughts.list_with_echoes())
    by_id = Map.new(chains, &{&1.id, Enum.map(&1.thoughts, fn t -> t.id end)})

    assert by_id[first.id] == [first.id]
    assert by_id[second.id] == [second.id]
    assert by_id[third.id] == [third.id]
    assert Enum.all?(chains, fn chain -> Enum.all?(chain.thoughts, &is_list(&1.echoes)) end)
  end

  test "admin_chains/1 brings in a chain's older Thoughts with its newest",
       %{stream: %{chain: [first, second, third]}} do
    assert [%{id: id, thoughts: thoughts}] = Thoughts.admin_chains([third])
    assert id == first.id
    assert Enum.map(thoughts, & &1.id) == [first.id, second.id, third.id]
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

  describe "deleted Thoughts" do
    setup %{stream: %{chain: [first, second, third]}} do
      Repo.update!(Ecto.Changeset.change(second, deleted_at: DateTime.utc_now(:second)))
      %{first: first, deleted: second, third: third}
    end

    test "are left out of list/0, recent/1 and get_by_number/1", %{deleted: deleted} do
      refute Enum.any?(Thoughts.list(), &(&1.id == deleted.id))
      refute Enum.any?(Thoughts.recent(100), &(&1.id == deleted.id))
      refute Thoughts.get_by_number(deleted.number)
    end

    test "are skipped by newer/1, older/1 and follow_up/1", %{first: first, third: third} do
      assert Thoughts.newer(first).id == third.id
      assert Thoughts.older(third).id == first.id
      refute Thoughts.follow_up(first)
    end

    test "aren't shown as the Thought a follow-up follows", %{third: third} do
      assert Thoughts.get_by_number(third.number).follows == nil
    end
  end

  test "only published Echoes are shown" do
    thought =
      thought_fixture(%{
        echoes: [
          %{
            platform: "bluesky",
            state: :published,
            url: "https://bsky.app/profile/bf.lol/post/x"
          },
          %{platform: "LinkedIn", state: :pending}
        ]
      })

    assert [%{platform: "bluesky"}] = Thoughts.get_by_number(thought.number).echoes
  end
end
