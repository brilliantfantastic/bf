defmodule BrilliantFantastic.Thoughts.Workers.ConnectionCheckTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  @moduletag :capture_log

  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures
  import Swoosh.TestAssertions

  alias BrilliantFantastic.Connections.AtProto
  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{Echo, Workers}

  defp run, do: perform_job(Workers.ConnectionCheck, %{})

  defp echo_fixture(attrs) do
    thought = thought_fixture(%{echoes: [attrs]})
    Repo.get_by!(Echo, thought_id: thought.id)
  end

  defp published_bluesky_echo(rkey) do
    echo_fixture(%{
      platform: "bluesky",
      state: :published,
      url: "https://bsky.app/profile/bf.lol/post/#{rkey}",
      platform_id: "at://did:plc:jamie/app.bsky.feed.post/#{rkey}"
    })
  end

  # Answers getRecord with a post for the keys in `present`, RecordNotFound
  # for the rest, and refuses any other call.
  defp stub_bluesky(present) do
    Req.Test.stub(AtProto, fn conn ->
      assert conn.request_path == "/xrpc/com.atproto.repo.getRecord"
      params = Plug.Conn.fetch_query_params(conn).query_params

      if params["rkey"] in present do
        Req.Test.json(conn, %{"uri" => "at://x", "value" => %{}})
      else
        conn |> Plug.Conn.put_status(400) |> Req.Test.json(%{"error" => "RecordNotFound"})
      end
    end)
  end

  describe "Bluesky Echoes" do
    setup do
      bluesky_connection_fixture()
      :ok
    end

    test "marks the ones gone from Bluesky removed, and says so" do
      Thoughts.subscribe_echoes()
      stub_bluesky(["3here"])
      here = published_bluesky_echo("3here")
      gone = published_bluesky_echo("3gone")

      assert run() == :ok

      assert Repo.get!(Echo, here.id).state == :published
      assert Repo.get!(Echo, gone.id).state == :removed
      assert_receive {:echo_changed, %Echo{state: :removed, id: id}}
      assert id == gone.id
    end

    test "leaves an Echo alone when Bluesky can't be reached" do
      Req.Test.stub(AtProto, fn conn ->
        conn |> Plug.Conn.put_status(502) |> Req.Test.json(%{"error" => "BadGateway"})
      end)

      echo = published_bluesky_echo("3aaa")

      assert run() == :ok
      assert Repo.get!(Echo, echo.id).state == :published
    end

    test "checks only Echoes from the last 30 days" do
      stub_bluesky([])
      echo = published_bluesky_echo("3old")

      echo
      |> Ecto.Changeset.change(
        inserted_at: DateTime.add(DateTime.utc_now(), -31, :day) |> DateTime.truncate(:second)
      )
      |> Repo.update!()

      assert run() == :ok
      assert Repo.get!(Echo, echo.id).state == :published
    end

    test "checks only published Echoes" do
      stub_bluesky([])

      echo =
        echo_fixture(%{
          platform: "bluesky",
          state: :failed,
          platform_id: "at://did:plc:jamie/app.bsky.feed.post/3aaa"
        })

      assert run() == :ok
      assert Repo.get!(Echo, echo.id).state == :failed
    end
  end

  describe "LinkedIn" do
    setup do
      bluesky_connection_fixture()
      :ok
    end

    test "emails from 7 days before the token expires" do
      linkedin_connection_fixture(DateTime.add(DateTime.utc_now(), 7, :day))

      assert run() == :ok
      assert_email_sent(subject: "LinkedIn disconnects in 7 days")
    end

    test "doesn't email earlier than that" do
      linkedin_connection_fixture(DateTime.add(DateTime.utc_now(), 8, :day))

      assert run() == :ok
      assert_no_email_sent()
    end

    test "emails once it has expired" do
      linkedin_connection_fixture(DateTime.add(DateTime.utc_now(), -1, :day))

      assert run() == :ok
      assert_email_sent(subject: "LinkedIn is disconnected", to: [{"", "jamie@bf.lol"}])
    end

    test "doesn't email when LinkedIn was never connected" do
      assert run() == :ok
      assert_no_email_sent()
    end
  end

  describe "the Bluesky session" do
    test "emails when Bluesky can't be signed in to" do
      bluesky_connection_fixture(%{
        "access_jwt" => jwt(DateTime.add(DateTime.utc_now(), -1, :hour))
      })

      Req.Test.stub(AtProto, fn conn ->
        conn |> Plug.Conn.put_status(401) |> Req.Test.json(%{"error" => "AuthenticationRequired"})
      end)

      assert run() == :ok
      assert_email_sent(fn email -> assert email.subject == "Bluesky is disconnected" end)
    end

    test "doesn't email when the session works" do
      bluesky_connection_fixture()

      assert run() == :ok
      assert_no_email_sent()
    end

    test "doesn't email when Bluesky only couldn't be reached" do
      bluesky_connection_fixture(%{
        "access_jwt" => jwt(DateTime.add(DateTime.utc_now(), -1, :hour))
      })

      Req.Test.stub(AtProto, fn conn ->
        conn |> Plug.Conn.put_status(503) |> Req.Test.json(%{"error" => "Unavailable"})
      end)

      assert run() == :ok
      assert_no_email_sent()
    end
  end
end
