defmodule BrilliantFantastic.Thoughts.PublishTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{Echo, PublishEcho}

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
        do: assert_enqueued(worker: PublishEcho, args: %{echo_id: echo.id}, queue: :echoes)
  end

  test "publish/2 with no platforms is on the site alone" do
    assert {:ok, thought} = Thoughts.publish(%{body: "Just here"}, [])
    assert thought.echoes == []
    refute_enqueued(worker: PublishEcho)
  end

  test "publish/2 ignores platforms it doesn't know" do
    assert {:ok, thought} = Thoughts.publish(%{body: "Hi"}, ["myspace", "bluesky"])
    assert [%{platform: "bluesky"}] = thought.echoes
  end

  test "publish/2 refuses a blank Thought and saves nothing" do
    assert {:error, changeset} = Thoughts.publish(%{body: "   "}, ["bluesky"])
    assert %{body: [_]} = errors_on(changeset)
    assert Repo.aggregate(Echo, :count) == 0
    refute_enqueued(worker: PublishEcho)
  end

  test "last_platforms/0 is the newest Thought's platforms, or nil before the first" do
    assert Thoughts.last_platforms() == nil

    thought_fixture(%{number: 1, echoes: [%{platform: "bluesky", state: :failed}]})
    thought_fixture(%{number: 2, echoes: [%{platform: "linkedin", state: :pending}]})
    assert Thoughts.last_platforms() == ["linkedin"]

    thought_fixture(%{number: 3})
    assert Thoughts.last_platforms() == []
  end

  test "the PublishEcho job waits for the code that sends it" do
    assert {:snooze, _seconds} = perform_job(PublishEcho, %{echo_id: 1})
  end
end
