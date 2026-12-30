defmodule BrilliantFantastic.Thoughts.EchoActionsTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{Echo, Workers}

  defp echo_fixture(attrs) do
    thought = thought_fixture(%{echoes: [Map.merge(%{platform: "linkedin"}, attrs)]})
    Repo.get_by!(Echo, thought_id: thought.id)
  end

  describe "list_with_echoes/0" do
    test "has every Echo, whatever its state, and leaves out deleted Thoughts" do
      thought =
        thought_fixture(%{
          echoes: [%{platform: "bluesky", state: :failed}, %{platform: "linkedin"}]
        })

      deleted = thought_fixture(%{})
      Repo.update!(Ecto.Changeset.change(deleted, deleted_at: DateTime.utc_now(:second)))

      assert [listed] = Thoughts.list_with_echoes()
      assert listed.id == thought.id

      assert Enum.map(listed.echoes, &{&1.platform, &1.state}) ==
               [{"bluesky", :failed}, {"linkedin", :pending}]
    end
  end

  describe "retry_echo/1" do
    test "makes a failed Echo pending, queues a job and says so" do
      Thoughts.subscribe_echoes()
      echo = echo_fixture(%{state: :failed, last_error: "LinkedIn didn't answer"})

      assert {:ok, %Echo{state: :pending, last_error: nil}} = Thoughts.retry_echo(echo)
      assert_enqueued(worker: Workers.Echo, args: %{echo_id: echo.id})
      assert_receive {:echo_changed, %Echo{id: id, state: :pending}} when id == echo.id
    end

    test "keeps the posts saved for a Bluesky thread" do
      echo =
        echo_fixture(%{
          platform: "bluesky",
          state: :failed,
          parts: [%{key: "3abc", record: %{"text" => "Hello."}}]
        })

      assert {:ok, %Echo{parts: [%{key: "3abc"}]}} = Thoughts.retry_echo(echo)
    end

    test "queues again after an earlier job was discarded" do
      echo = echo_fixture(%{state: :failed})
      {:ok, job} = Oban.insert(Workers.Echo.new_for(echo.id))
      Repo.update_all(from(j in Oban.Job, where: j.id == ^job.id), set: [state: "discarded"])

      assert {:ok, _echo} = Thoughts.retry_echo(echo)
      assert [_new] = all_enqueued(worker: Workers.Echo, args: %{echo_id: echo.id})
    end

    test "leaves any other Echo alone" do
      echo = echo_fixture(%{state: :uncertain})

      assert {:error, :not_failed} = Thoughts.retry_echo(echo)
      refute_enqueued(worker: Workers.Echo)
    end
  end

  describe "send_echo_again/1" do
    test "makes an uncertain Echo pending, without its saved post, and queues a job" do
      echo =
        echo_fixture(%{
          state: :uncertain,
          last_error: "LinkedIn took too long",
          parts: [%{record: %{"commentary" => "Hello."}}]
        })

      assert {:ok, %Echo{state: :pending, parts: []}} = Thoughts.send_echo_again(echo)
      assert Repo.reload!(echo).parts == []
      assert_enqueued(worker: Workers.Echo, args: %{echo_id: echo.id})
    end

    test "leaves any other Echo alone" do
      echo = echo_fixture(%{state: :failed})
      assert {:error, :not_uncertain} = Thoughts.send_echo_again(echo)
    end
  end

  describe "mark_echo_posted/2" do
    test "publishes an uncertain Echo at the address given, with the URN it names" do
      Thoughts.subscribe_echoes()
      echo = echo_fixture(%{state: :uncertain, last_error: "LinkedIn took too long"})
      url = "https://www.linkedin.com/feed/update/urn:li:share:7300000000000000000/"

      assert {:ok, published} = Thoughts.mark_echo_posted(echo, %{"url" => " #{url} "})
      assert published.state == :published
      assert published.url == url
      assert published.platform_id == "urn:li:share:7300000000000000000"
      assert published.last_error == nil
      assert_receive {:echo_changed, %Echo{state: :published}}
      refute_enqueued(worker: Workers.Echo)
    end

    test "reads a percent-encoded URN" do
      echo = echo_fixture(%{state: :uncertain})
      url = "https://www.linkedin.com/feed/update/urn%3Ali%3AugcPost%3A7300000000000000001"

      assert {:ok, published} = Thoughts.mark_echo_posted(echo, %{"url" => url})
      assert published.platform_id == "urn:li:ugcPost:7300000000000000001"
    end

    test "takes an address with no URN, leaving the platform id empty" do
      echo = echo_fixture(%{state: :uncertain})
      url = "https://www.linkedin.com/posts/jamie_a-thought-activity-7300000000000000002-AbCd"

      assert {:ok, published} = Thoughts.mark_echo_posted(echo, %{"url" => url})
      assert published.url == url
      assert published.platform_id == nil
    end

    test "for a follow-up's comment, takes only the comment's URN, never its post's" do
      echo =
        echo_fixture(%{
          state: :uncertain,
          parts: [%{record: %{"object" => "urn:li:share:7300000000000000000"}}]
        })

      comment = "urn:li:comment:(urn:li:activity:7300000000000000009,7300000000000000010)"

      url =
        "https://www.linkedin.com/feed/update/urn:li:share:7300000000000000000/?commentUrn=" <>
          URI.encode_www_form(comment)

      assert {:ok, published} = Thoughts.mark_echo_posted(echo, %{"url" => url})
      assert published.platform_id == comment

      echo = Repo.update!(Ecto.Changeset.change(published, state: :uncertain, platform_id: nil))
      url = "https://www.linkedin.com/feed/update/urn:li:share:7300000000000000000/"

      assert {:ok, published} = Thoughts.mark_echo_posted(echo, %{"url" => url})
      assert published.platform_id == nil
    end

    test "refuses an address that isn't on the platform" do
      echo = echo_fixture(%{state: :uncertain})

      for url <- ["", "https://bsky.app/profile/bf.lol/post/x", "http://linkedin.com/x", "nope"] do
        assert {:error, changeset} = Thoughts.mark_echo_posted(echo, %{"url" => url})
        assert errors_on(changeset)[:url]
      end

      assert Repo.reload!(echo).state == :uncertain
    end

    test "leaves any other Echo alone" do
      echo = echo_fixture(%{state: :failed})

      assert {:error, :not_uncertain} =
               Thoughts.mark_echo_posted(echo, %{"url" => "https://www.linkedin.com/x"})
    end
  end
end
