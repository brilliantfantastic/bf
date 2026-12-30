defmodule BrilliantFantastic.Thoughts.Workers.DeleteEchoTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Connections.{AtProto, LinkedIn}
  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{Echo, Workers}

  defp echo_fixture(attrs) do
    thought = thought_fixture(%{echoes: [Map.merge(%{state: :deleting}, attrs)]})
    Repo.get_by!(Echo, thought_id: thought.id)
  end

  defp run(echo, opts \\ []), do: perform_job(Workers.DeleteEcho, %{echo_id: echo.id}, opts)

  defp parts(keys) do
    for key <- keys do
      %{
        key: key,
        uri: "at://did:plc:jamie/app.bsky.feed.post/#{key}",
        url: "https://bsky.app/profile/bf.lol/post/#{key}"
      }
    end
  end

  describe "a Bluesky Echo" do
    setup do
      bluesky_connection_fixture(%{
        "access_jwt" => jwt(DateTime.add(DateTime.utc_now(), 2, :hour))
      })

      :ok
    end

    # Stubs Bluesky: every deleteRecord is sent to the test as
    # {:delete_record, body} and answered by `answer`, :ok or a response.
    defp stub_bluesky(answer) do
      test = self()

      Req.Test.stub(AtProto, fn conn ->
        assert conn.request_path == "/xrpc/com.atproto.repo.deleteRecord"
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(test, {:delete_record, Jason.decode!(body)})

        case answer do
          :ok -> Req.Test.json(conn, %{})
          {status, json} -> conn |> Plug.Conn.put_status(status) |> Req.Test.json(json)
        end
      end)
    end

    test "deletes every post in the thread, replies first, and says so" do
      Thoughts.subscribe_echoes()
      stub_bluesky(:ok)
      echo = echo_fixture(%{platform: "bluesky", state: :published, url: "https://bsky.app/x"})
      echo = echo |> Echo.changeset(%{parts: parts(["3aaa", "3bbb"])}) |> Repo.update!()

      assert run(echo) == :ok

      assert_received {:delete_record, %{"rkey" => "3bbb"} = second}
      assert_received {:delete_record, %{"rkey" => "3aaa"}}
      assert second["repo"] == "did:plc:jamie"
      assert second["collection"] == "app.bsky.feed.post"

      assert %{state: :deleted, last_error: nil} = Repo.get!(Echo, echo.id)
      assert_receive {:echo_changed, %Echo{state: :deleting}}
      assert_receive {:echo_changed, %Echo{state: :deleted}}
    end

    test "deletes by the AT URI when there are no parts" do
      stub_bluesky(:ok)

      echo =
        echo_fixture(%{
          platform: "bluesky",
          platform_id: "at://did:plc:jamie/app.bsky.feed.post/3ccc"
        })

      assert run(echo) == :ok
      assert_received {:delete_record, %{"rkey" => "3ccc"}}
      assert Repo.get!(Echo, echo.id).state == :deleted
    end

    test "is deleted without a request when nothing was sent" do
      Req.Test.stub(AtProto, fn _conn -> flunk("no request expected") end)
      echo = echo_fixture(%{platform: "bluesky"})

      assert run(echo) == :ok
      assert Repo.get!(Echo, echo.id).state == :deleted
    end

    test "tries again after an error, and fails after the last attempt" do
      stub_bluesky({503, %{"error" => "InternalServerError"}})
      echo = echo_fixture(%{platform: "bluesky", parts: parts(["3aaa"])})

      assert {:error, _message} = run(echo)

      assert %{state: :deleting, last_error: "Couldn't delete it from Bluesky" <> _} =
               Repo.get!(Echo, echo.id)

      assert {:error, _message} = run(echo, attempt: 5, max_attempts: 5)
      assert Repo.get!(Echo, echo.id).state == :delete_failed
    end

    test "fails at once when Bluesky refuses" do
      stub_bluesky({400, %{"error" => "InvalidRequest", "message" => "Nope"}})
      echo = echo_fixture(%{platform: "bluesky", parts: parts(["3aaa"])})

      assert {:cancel, _message} = run(echo)

      assert %{state: :delete_failed, last_error: "Bluesky refused to delete it: Nope"} =
               Repo.get!(Echo, echo.id)
    end

    test "fails at once as \"reconnect needed\" when the session has expired" do
      stub_bluesky({400, %{"error" => "ExpiredToken"}})
      echo = echo_fixture(%{platform: "bluesky", parts: parts(["3aaa"])})

      assert run(echo) == {:cancel, :reconnect_needed}

      assert %{state: :delete_failed, last_error: "reconnect needed"} =
               Repo.get!(Echo, echo.id)
    end
  end

  describe "a LinkedIn Echo" do
    setup do
      linkedin_connection_fixture()
      :ok
    end

    @urn "urn:li:share:7000000000000000001"

    defp stub_linkedin(status) do
      test = self()

      Req.Test.stub(LinkedIn, fn conn ->
        send(test, {:request, conn.method, conn.request_path})

        conn
        |> Plug.Conn.put_status(status)
        |> Req.Test.json(%{"message" => "Nope", "status" => status})
      end)
    end

    test "deletes the post by its URN" do
      stub_linkedin(204)
      echo = echo_fixture(%{platform: "linkedin", platform_id: @urn})

      assert run(echo) == :ok
      assert_received {:request, "DELETE", "/rest/posts/urn%3Ali%3Ashare%3A7000000000000000001"}
      assert Repo.get!(Echo, echo.id).state == :deleted
    end

    test "deletes a follow-up's comment by its post's URN and its ID" do
      stub_linkedin(204)

      echo =
        echo_fixture(%{
          platform: "linkedin",
          platform_id: "urn:li:comment:(urn:li:activity:7000000000000000009,7000000000000000010)",
          parts: [%{record: %{"object" => @urn, "message" => %{"text" => "More."}}}]
        })

      assert run(echo) == :ok

      assert_received {:request, "DELETE",
                       "/rest/socialActions/urn%3Ali%3Ashare%3A7000000000000000001/comments/7000000000000000010"}

      refute_received {:request, "DELETE", "/rest/posts/" <> _urn}
      assert Repo.get!(Echo, echo.id).state == :deleted
    end

    test "fails at once, for removal by hand, when a comment's own URN isn't known" do
      Req.Test.stub(LinkedIn, fn _conn -> flunk("no request expected") end)

      echo =
        echo_fixture(%{
          platform: "linkedin",
          url: "https://www.linkedin.com/feed/update/#{@urn}/",
          platform_id: @urn,
          parts: [%{record: %{"object" => @urn}}]
        })

      assert {:cancel, _message} = run(echo)
      assert %{state: :delete_failed} = Repo.get!(Echo, echo.id)
    end

    test "is deleted when LinkedIn says the post is already gone" do
      stub_linkedin(404)
      echo = echo_fixture(%{platform: "linkedin", platform_id: @urn})

      assert run(echo) == :ok
      assert Repo.get!(Echo, echo.id).state == :deleted
    end

    test "fails at once, for removal by hand, when it was sent but LinkedIn never named it" do
      Req.Test.stub(LinkedIn, fn _conn -> flunk("no request expected") end)

      echo =
        echo_fixture(%{
          platform: "linkedin",
          url: "https://www.linkedin.com/posts/jamie_a-thought-activity-1-AbCd",
          parts: [%{record: %{"commentary" => "Hello."}}]
        })

      assert {:cancel, _message} = run(echo)

      assert %{state: :delete_failed, last_error: "LinkedIn never said" <> _} =
               Repo.get!(Echo, echo.id)
    end

    test "is deleted without a request when nothing was sent" do
      Req.Test.stub(LinkedIn, fn _conn -> flunk("no request expected") end)
      echo = echo_fixture(%{platform: "linkedin"})

      assert run(echo) == :ok
      assert Repo.get!(Echo, echo.id).state == :deleted
    end

    test "fails at once as \"reconnect needed\" when the token no longer works" do
      stub_linkedin(401)
      echo = echo_fixture(%{platform: "linkedin", platform_id: @urn})

      assert run(echo) == {:cancel, :reconnect_needed}
      assert %{state: :delete_failed, last_error: "reconnect needed"} = Repo.get!(Echo, echo.id)
    end

    test "fails at once when LinkedIn refuses" do
      stub_linkedin(403)
      echo = echo_fixture(%{platform: "linkedin", platform_id: @urn})

      assert {:cancel, _message} = run(echo)

      assert %{state: :delete_failed, last_error: "LinkedIn refused to delete it (403): Nope"} =
               Repo.get!(Echo, echo.id)
    end
  end

  test "deletes an Echo its sending job published after the delete was asked for" do
    linkedin_connection_fixture()
    Req.Test.stub(LinkedIn, fn conn -> Plug.Conn.send_resp(conn, 204, "") end)

    echo =
      echo_fixture(%{
        platform: "linkedin",
        state: :published,
        url: "https://www.linkedin.com/feed/update/#{@urn}/",
        platform_id: @urn
      })

    assert run(echo) == :ok
    assert Repo.get!(Echo, echo.id).state == :deleted
  end

  test "leaves an Echo that's already deleted alone" do
    echo = echo_fixture(%{platform: "linkedin", state: :deleted})

    assert run(echo) == :ok
    assert Repo.get!(Echo, echo.id).state == :deleted
  end

  test "snoozes an Echo for a platform with no publisher" do
    echo = echo_fixture(%{platform: "instagram"})

    assert run(echo) == {:snooze, 3600}
    assert Repo.get!(Echo, echo.id).state == :deleting
  end
end
