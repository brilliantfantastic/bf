defmodule BrilliantFantastic.Thoughts.DeleteTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{Echo, Thought, Workers}

  defp published(platform),
    do: %{platform: platform, state: :published, url: "https://#{platform}.example/post"}

  defp echoes(thought), do: Repo.all(from e in Echo, where: e.thought_id == ^thought.id)

  describe "delete_thought/1" do
    test "takes the Thought off the site, keeping its number" do
      thought = thought_fixture(%{number: 7})

      assert {:ok, %Thought{deleted_at: %DateTime{}}} = Thoughts.delete_thought(thought)

      assert Thoughts.get_by_number(7) == nil
      assert Thoughts.list() == []
      assert Thoughts.recent(10) == []
      assert Thoughts.deleted?(7)
      assert Thoughts.next_number() == 8
    end

    test "leaves its follow-ups up, no longer following it" do
      thought = thought_fixture(%{})
      follow_up = thought_fixture(%{follows: thought})

      assert {:ok, _deleted} = Thoughts.delete_thought(thought)

      assert Repo.reload!(follow_up).follows_id == nil
      assert [listed] = Thoughts.list()
      assert listed.id == follow_up.id
    end

    test "starts deleting each Echo with a job, and says so" do
      Thoughts.subscribe_echoes()

      thought =
        thought_fixture(%{
          echoes: [published("bluesky"), %{platform: "linkedin", state: :failed}]
        })

      assert {:ok, _deleted} = Thoughts.delete_thought(thought)

      for echo <- echoes(thought) do
        assert echo.state == :deleting
        assert_enqueued(worker: Workers.DeleteEcho, args: %{echo_id: echo.id})
        assert_receive {:echo_changed, %Echo{id: id, state: :deleting}} when id == echo.id
      end
    end

    test "leaves Echoes that are already deleted alone" do
      thought = thought_fixture(%{echoes: [%{platform: "bluesky", state: :deleted}]})

      assert {:ok, _deleted} = Thoughts.delete_thought(thought)

      assert [%Echo{state: :deleted}] = echoes(thought)
      refute_enqueued(worker: Workers.DeleteEcho)
    end

    test "queues deleting its files from Tigris, and keeps their keys" do
      thought =
        thought_fixture(%{
          images: [%{key: "thoughts/photos/a.jpg"}],
          link_card: %{url: "https://example.com", image_key: "thoughts/cards/b.webp"},
          video: %{key: "thoughts/c.mp4", poster_key: "thoughts/c.webp"}
        })

      assert {:ok, deleted} = Thoughts.delete_thought(thought)

      assert_enqueued(
        worker: Workers.DeleteMedia,
        args: %{
          keys: [
            "thoughts/photos/a.jpg",
            "thoughts/cards/b.webp",
            "thoughts/c.mp4",
            "thoughts/c.webp"
          ]
        }
      )

      assert [%{key: "thoughts/photos/a.jpg"}] = Repo.reload!(deleted).images
    end

    test "queues no file deleting for a Thought without files" do
      assert {:ok, _deleted} = Thoughts.delete_thought(thought_fixture(%{}))
      refute_enqueued(worker: Workers.DeleteMedia)
    end

    test "won't delete a Thought twice" do
      thought = thought_fixture(%{})
      {:ok, deleted} = Thoughts.delete_thought(thought)

      assert Thoughts.delete_thought(deleted) == {:error, :already_deleted}
    end

    test "leaves the Thought in the admin until all its Echoes are deleted" do
      thought = thought_fixture(%{echoes: [published("bluesky")]})
      {:ok, _deleted} = Thoughts.delete_thought(thought)

      assert [%Thought{deleted_at: %DateTime{}}] = Thoughts.list_with_echoes()

      Repo.update_all(Echo, set: [state: :deleted])
      assert Thoughts.list_with_echoes() == []
    end
  end

  describe "delete_echo/1" do
    test "starts deleting one Echo with a job, while its Thought stays" do
      Thoughts.subscribe_echoes()
      thought = thought_fixture(%{echoes: [published("bluesky"), published("linkedin")]})
      [bluesky, linkedin] = Enum.sort_by(echoes(thought), & &1.platform)

      assert {:ok, %Echo{state: :deleting}} = Thoughts.delete_echo(bluesky)

      assert_enqueued(worker: Workers.DeleteEcho, args: %{echo_id: bluesky.id})
      refute_enqueued(worker: Workers.DeleteEcho, args: %{echo_id: linkedin.id})
      assert_receive {:echo_changed, %Echo{state: :deleting}}
      assert Repo.reload!(linkedin).state == :published
      assert Thoughts.get_by_number(thought.number)
    end

    test "tries again after a delete failed, though the last job was cancelled" do
      thought = thought_fixture(%{echoes: [%{platform: "bluesky", state: :delete_failed}]})
      [echo] = echoes(thought)
      {:ok, job} = Oban.insert(Workers.DeleteEcho.new_for(echo.id))
      Repo.update_all(from(j in Oban.Job, where: j.id == ^job.id), set: [state: "cancelled"])

      assert {:ok, %Echo{state: :deleting, last_error: nil}} = Thoughts.delete_echo(echo)
      assert [_new] = all_enqueued(worker: Workers.DeleteEcho, args: %{echo_id: echo.id})
    end

    test "leaves an Echo that isn't on its platform alone" do
      thought =
        thought_fixture(%{
          echoes: [
            %{platform: "bluesky", state: :pending},
            %{platform: "linkedin", state: :deleted}
          ]
        })

      for echo <- echoes(thought) do
        assert Thoughts.delete_echo(echo) == {:error, :not_deletable}
      end

      refute_enqueued(worker: Workers.DeleteEcho)
    end
  end

  test "a sending job leaves an Echo that's being deleted alone" do
    thought = thought_fixture(%{echoes: [%{platform: "bluesky", state: :deleting}]})
    [echo] = echoes(thought)

    assert perform_job(Workers.Echo, %{echo_id: echo.id}) == :ok
    assert Repo.reload!(echo).state == :deleting
  end
end
