defmodule BrilliantFantastic.Thoughts.PublishTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{Echo, Workers}

  test "publish/2 saves the Thought with the next number, and a pending Echo and job per platform" do
    thought_fixture(%{number: 41})

    thought_fixture(%{number: 42})
    |> Ecto.Changeset.change(deleted_at: DateTime.utc_now(:second))
    |> Repo.update!()

    card = %{
      url: "https://example.com",
      title: "Example",
      description: "",
      image_key: "thoughts/cards/x.webp"
    }

    assert {:ok, thought} =
             Thoughts.publish(%{body: "Hello https://example.com", link_card: card}, [
               "linkedin",
               "bluesky"
             ])

    assert thought.number == 43
    assert thought.link_card.image_key == "thoughts/cards/x.webp"
    assert Thoughts.get_by_number(43).body == "Hello https://example.com"

    echoes = Repo.all(from e in Echo, where: e.thought_id == ^thought.id, order_by: e.platform)

    assert [%{platform: "bluesky", state: :pending}, %{platform: "linkedin", state: :pending}] =
             echoes

    for echo <- echoes,
        do: assert_enqueued(worker: Workers.Echo, args: %{echo_id: echo.id}, queue: :echoes)
  end

  test "publish/2 with no platforms is on the site alone" do
    assert {:ok, thought} = Thoughts.publish(%{body: "Just here"}, [])
    assert thought.echoes == []
    refute_enqueued(worker: Workers.Echo)
  end

  test "publish/2 ignores platforms it doesn't know" do
    assert {:ok, thought} = Thoughts.publish(%{body: "Hi"}, ["myspace", "bluesky"])
    assert [%{platform: "bluesky"}] = thought.echoes
  end

  test "publish/2 refuses a blank Thought and saves nothing" do
    assert {:error, changeset} = Thoughts.publish(%{body: "   "}, ["bluesky"])
    assert %{body: [_]} = errors_on(changeset)
    assert Repo.aggregate(Echo, :count) == 0
    refute_enqueued(worker: Workers.Echo)
  end

  test "last_platforms/0 is the newest Thought's platforms, or nil before the first" do
    assert Thoughts.last_platforms() == nil

    thought_fixture(%{number: 1, echoes: [%{platform: "bluesky", state: :failed}]})
    thought_fixture(%{number: 2, echoes: [%{platform: "linkedin", state: :pending}]})
    assert Thoughts.last_platforms() == ["linkedin"]

    thought_fixture(%{number: 3})
    assert Thoughts.last_platforms() == []
  end

  test "publish/2 with :follows_id follows the last Thought in that one's chain" do
    first = thought_fixture()
    second = thought_fixture(%{follows: first})

    assert {:ok, thought} =
             Thoughts.publish(%{body: "And another thing", follows_id: first.id}, [])

    assert thought.follows_id == second.id
    assert Enum.map(Thoughts.chain(thought), & &1.id) == [first.id, second.id, thought.id]
  end

  test "publish/2 posts on its own when the Thought it follows was deleted" do
    gone =
      thought_fixture()
      |> Ecto.Changeset.change(deleted_at: DateTime.utc_now(:second))
      |> Repo.update!()

    assert {:ok, thought} = Thoughts.publish(%{body: "Still here", follows_id: gone.id}, [])
    assert thought.follows_id == nil
  end
end
