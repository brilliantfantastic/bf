defmodule BrilliantFantastic.Thoughts.Workers.EchoTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Connections.AtProto
  alias BrilliantFantastic.Connections.AtProto.ContentId
  alias BrilliantFantastic.Media
  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts.{Echo, Workers}

  setup do
    bluesky_connection_fixture(%{"access_jwt" => jwt(DateTime.add(DateTime.utc_now(), 2, :hour))})
    :ok
  end

  defp echo_fixture(thought_attrs, platform \\ "bluesky") do
    thought = thought_fixture(Map.put(thought_attrs, :echoes, [%{platform: platform}]))
    Repo.get_by!(Echo, thought_id: thought.id)
  end

  defp run(echo, opts \\ []), do: perform_job(Workers.Echo, %{echo_id: echo.id}, opts)

  # Stubs Bluesky: every applyWrites is sent to the test as
  # {:apply_writes, body} and answered by `answer`, a status or a response.
  defp stub_bluesky(answer, routes \\ %{}) do
    test = self()

    Req.Test.stub(AtProto, fn conn ->
      case {conn.request_path, routes[conn.request_path]} do
        {_path, route} when is_function(route) ->
          route.(conn)

        {"/xrpc/com.atproto.repo.applyWrites", nil} ->
          {:ok, body, conn} = Plug.Conn.read_body(conn)
          body = Jason.decode!(body)
          send(test, {:apply_writes, body})
          respond(conn, answer, body)

        {"/xrpc/com.atproto.repo.getRecord", nil} ->
          conn |> Plug.Conn.put_status(400) |> Req.Test.json(%{"error" => "RecordNotFound"})

        {"/xrpc/com.atproto.identity.resolveHandle", nil} ->
          conn |> Plug.Conn.put_status(400) |> Req.Test.json(%{"error" => "InvalidRequest"})
      end
    end)
  end

  defp respond(conn, :ok, body) do
    results =
      for write <- body["writes"] do
        %{"uri" => "at://did:plc:jamie/app.bsky.feed.post/#{write["rkey"]}", "cid" => "bafy"}
      end

    Req.Test.json(conn, %{"results" => results})
  end

  defp respond(conn, status, _body) when is_integer(status) do
    conn |> Plug.Conn.put_status(status) |> Req.Test.json(%{"error" => "InternalServerError"})
  end

  defp respond(conn, {status, json}, _body),
    do: conn |> Plug.Conn.put_status(status) |> Req.Test.json(json)

  describe "a Bluesky Echo" do
    test "goes out as one applyWrites call, each reply naming the posts above it" do
      stub_bluesky(:ok)
      echo = echo_fixture(%{body: "First post.\n---\nSecond post."})

      assert run(echo) == :ok

      assert_received {:apply_writes, %{"repo" => "did:plc:jamie", "writes" => writes}}
      assert [first, second] = Enum.map(writes, & &1["value"])
      assert first["text"] == "First post."
      assert second["text"] == "Second post."

      echo = Repo.get!(Echo, echo.id)
      assert echo.state == :published
      assert echo.attempts == 1
      assert echo.last_error == nil
      assert [part1, part2] = echo.parts
      assert Enum.map(writes, & &1["rkey"]) == [part1.key, part2.key]
      assert echo.url == "https://bsky.app/profile/bf.lol/post/#{part1.key}"
      assert echo.platform_id == part1.uri
      assert echo.response["results"]

      assert part2.record["reply"]["root"] == %{"uri" => part1.uri, "cid" => ContentId.of(first)}
      assert part2.cid == ContentId.of(second)
    end

    test "turns links, hashtags and mentions that resolve into facets" do
      stub_bluesky(:ok, %{
        "/xrpc/com.atproto.identity.resolveHandle" => fn conn ->
          assert conn.query_params == %{"handle" => "friend.example"}
          Req.Test.json(conn, %{"did" => "did:plc:friend"})
        end
      })

      echo = echo_fixture(%{body: "Hi @friend.example, see https://example.com #elixir"})

      assert run(echo) == :ok
      assert_received {:apply_writes, %{"writes" => [%{"value" => %{"facets" => facets}}]}}

      assert facets |> Enum.map(&hd(&1["features"])) |> Enum.map(& &1["$type"]) == [
               "app.bsky.richtext.facet#mention",
               "app.bsky.richtext.facet#link",
               "app.bsky.richtext.facet#tag"
             ]
    end

    test "turns a link card into an external embed with its image" do
      Req.Test.stub(Media, fn conn ->
        assert conn.request_path == "/thoughts/cards/card.webp"
        Plug.Conn.send_resp(conn, 200, "webp bytes")
      end)

      blob = %{
        "$type" => "blob",
        "ref" => %{"$link" => "bafkreie76hdtxuy4lxskdegw6j7esffjhjwvfrclyxerjua4fbxjqtoliu"},
        "mimeType" => "image/webp",
        "size" => 10
      }

      stub_bluesky(:ok, %{
        "/xrpc/com.atproto.repo.uploadBlob" => fn conn ->
          assert Plug.Conn.get_req_header(conn, "content-type") == ["image/webp"]
          assert {:ok, "webp bytes", conn} = Plug.Conn.read_body(conn)
          Req.Test.json(conn, %{"blob" => blob})
        end
      })

      echo =
        echo_fixture(%{
          body: "Worth a read.\n\nhttps://example.com/post",
          link_card: %{
            url: "https://example.com/post",
            title: "A post",
            description: "About things",
            image_key: "thoughts/cards/card.webp"
          }
        })

      assert run(echo) == :ok
      assert_received {:apply_writes, %{"writes" => [%{"value" => post}]}}

      assert post["text"] == "Worth a read."

      assert post["embed"] == %{
               "$type" => "app.bsky.embed.external",
               "external" => %{
                 "uri" => "https://example.com/post",
                 "title" => "A post",
                 "description" => "About things",
                 "thumb" => blob
               }
             }
    end

    test "puts a link card on the post that holds its link, as the review shows it" do
      stub_bluesky(:ok)

      echo =
        echo_fixture(%{
          body: "See https://example.com/post for more.\n---\nAnd another thing.",
          link_card: %{url: "https://example.com/post", title: "A post"}
        })

      assert run(echo) == :ok
      assert_received {:apply_writes, %{"writes" => [%{"value" => first}, %{"value" => second}]}}

      assert first["embed"]["external"]["uri"] == "https://example.com/post"
      refute Map.has_key?(second, "embed")
    end

    test "saves its posts before sending, and waits for another try after an unclear result" do
      stub_bluesky(500)
      echo = echo_fixture(%{body: "Hello."})

      assert {:error, message} = run(echo)
      assert message =~ "500"

      echo = Repo.get!(Echo, echo.id)
      assert echo.state == :pending
      assert echo.last_error == message
      assert echo.attempts == 1
      assert [%{key: key, record: %{"text" => "Hello."}}] = echo.parts
      assert_received {:apply_writes, %{"writes" => [%{"rkey" => ^key}]}}
    end

    test "after an unclear result, finds the first post and publishes without sending again" do
      stub_bluesky(500)
      echo = echo_fixture(%{body: "Hello."})
      {:error, _message} = run(echo)
      [%{key: key}] = Repo.get!(Echo, echo.id).parts

      stub_bluesky(:ok, %{
        "/xrpc/com.atproto.repo.getRecord" => fn conn ->
          assert conn.query_params == %{
                   "repo" => "did:plc:jamie",
                   "collection" => "app.bsky.feed.post",
                   "rkey" => key
                 }

          Req.Test.json(conn, %{"uri" => "at://did:plc:jamie/app.bsky.feed.post/#{key}"})
        end,
        "/xrpc/com.atproto.repo.applyWrites" => fn _conn -> flunk("sent again") end
      })

      assert run(echo, attempt: 2) == :ok

      echo = Repo.get!(Echo, echo.id)
      assert echo.state == :published
      assert echo.attempts == 2
      assert echo.url == "https://bsky.app/profile/bf.lol/post/#{key}"
    end

    test "after an unclear result, sends the very same request when the first post isn't there" do
      stub_bluesky(500)
      echo = echo_fixture(%{body: "First.\n---\nSecond."})
      {:error, _message} = run(echo)
      assert_received {:apply_writes, first_request}

      stub_bluesky(:ok)
      assert run(echo, attempt: 2) == :ok
      assert_received {:apply_writes, ^first_request}

      assert Repo.get!(Echo, echo.id).state == :published
    end

    test "fails after the last attempt" do
      stub_bluesky(503)
      echo = echo_fixture(%{body: "Hello."})

      assert {:error, _message} = run(echo, attempt: 5, max_attempts: 5)
      assert %{state: :failed, last_error: "Bluesky answered 503" <> _} = Repo.get!(Echo, echo.id)
    end

    test "fails at once when Bluesky refuses the posts" do
      stub_bluesky({400, %{"error" => "InvalidRequest", "message" => "Record is too long"}})
      echo = echo_fixture(%{body: "Hello."})

      assert {:cancel, _message} = run(echo)

      assert %{state: :failed, last_error: "Bluesky refused it: Record is too long"} =
               Repo.get!(Echo, echo.id)
    end

    test "fails at once as \"reconnect needed\" when the credentials no longer work" do
      Repo.delete_all(BrilliantFantastic.Connections.Connection)

      Req.Test.stub(AtProto, fn conn ->
        assert conn.request_path == "/xrpc/com.atproto.server.createSession"
        conn |> Plug.Conn.put_status(401) |> Req.Test.json(%{"error" => "AuthenticationRequired"})
      end)

      echo = echo_fixture(%{body: "Hello."})

      assert run(echo) == {:cancel, :reconnect_needed}

      assert %{state: :failed, last_error: "reconnect needed", parts: []} =
               Repo.get!(Echo, echo.id)
    end

    test "can be retried once it has failed" do
      stub_bluesky(:ok)
      echo = echo_fixture(%{body: "Hello."})
      echo |> Echo.changeset(%{state: :failed, attempts: 5}) |> Repo.update!()

      assert run(echo) == :ok
      assert %{state: :published, attempts: 6} = Repo.get!(Echo, echo.id)
    end
  end

  test "leaves an Echo that's already published alone" do
    Req.Test.stub(AtProto, fn _conn -> flunk("no request expected") end)

    echo =
      thought_fixture(%{
        echoes: [%{platform: "bluesky", state: :published, url: "https://bsky.app/x"}]
      }).id
      |> then(&Repo.get_by!(Echo, thought_id: &1))

    assert run(echo) == :ok
    assert Repo.get!(Echo, echo.id).state == :published
  end

  test "snoozes an Echo for a platform that can't be sent to yet" do
    echo = echo_fixture(%{body: "Hello."}, "linkedin")

    assert run(echo) == {:snooze, 3600}
    assert %{state: :pending, attempts: 0} = Repo.get!(Echo, echo.id)
  end
end
