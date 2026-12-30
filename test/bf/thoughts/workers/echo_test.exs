defmodule BrilliantFantastic.Thoughts.Workers.EchoTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Connections.{AtProto, LinkedIn}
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

    test "a follow-up replies to the last post of the Thought it follows, in that thread" do
      earlier =
        thought_fixture(%{
          echoes: [
            %{
              platform: "bluesky",
              state: :published,
              url: "https://bsky.app/profile/bf.lol/post/first",
              platform_id: "at://did:plc:jamie/app.bsky.feed.post/first",
              parts: [
                %{key: "first", uri: "at://did:plc:jamie/app.bsky.feed.post/first"},
                %{key: "last", uri: "at://did:plc:jamie/app.bsky.feed.post/last"}
              ]
            }
          ]
        })

      thought = thought_fixture(%{follows: earlier, echoes: [%{platform: "bluesky"}]})
      echo = Repo.get_by!(Echo, thought_id: thought.id)
      root = %{"uri" => "at://did:plc:jamie/app.bsky.feed.post/root", "cid" => "bafyroot"}

      stub_bluesky(:ok, %{
        "/xrpc/com.atproto.repo.getRecord" => fn conn ->
          assert conn.query_params["rkey"] == "last"

          Req.Test.json(conn, %{
            "uri" => "at://did:plc:jamie/app.bsky.feed.post/last",
            "cid" => "bafylast",
            "value" => %{"text" => "Earlier", "reply" => %{"root" => root, "parent" => root}}
          })
        end
      })

      assert run(echo) == :ok

      assert_received {:apply_writes, %{"writes" => [write]}}

      assert write["value"]["reply"] == %{
               "root" => root,
               "parent" => %{
                 "uri" => "at://did:plc:jamie/app.bsky.feed.post/last",
                 "cid" => "bafylast"
               }
             }
    end

    test "a follow-up to a backfilled post that started its thread replies to that post" do
      earlier =
        thought_fixture(%{
          echoes: [
            %{
              platform: "bluesky",
              state: :published,
              url: "https://bsky.app/profile/bf.lol/post/old",
              platform_id: "at://did:plc:jamie/app.bsky.feed.post/old"
            }
          ]
        })

      thought = thought_fixture(%{follows: earlier, echoes: [%{platform: "bluesky"}]})
      echo = Repo.get_by!(Echo, thought_id: thought.id)
      old = %{"uri" => "at://did:plc:jamie/app.bsky.feed.post/old", "cid" => "bafyold"}

      stub_bluesky(:ok, %{
        "/xrpc/com.atproto.repo.getRecord" => fn conn ->
          Req.Test.json(conn, Map.put(old, "value", %{"text" => "Old"}))
        end
      })

      assert run(echo) == :ok
      assert_received {:apply_writes, %{"writes" => [write]}}
      assert write["value"]["reply"] == %{"root" => old, "parent" => old}
    end

    test "a follow-up posts on its own when the post it follows is gone from Bluesky" do
      earlier =
        thought_fixture(%{
          echoes: [
            %{
              platform: "bluesky",
              state: :published,
              url: "https://bsky.app/profile/bf.lol/post/gone",
              platform_id: "at://did:plc:jamie/app.bsky.feed.post/gone"
            }
          ]
        })

      thought = thought_fixture(%{follows: earlier, echoes: [%{platform: "bluesky"}]})
      stub_bluesky(:ok)

      assert run(Repo.get_by!(Echo, thought_id: thought.id)) == :ok
      assert_received {:apply_writes, %{"writes" => [write]}}
      refute Map.has_key?(write["value"], "reply")
    end

    test "a follow-up posts on its own when the Thought it follows isn't on Bluesky" do
      earlier = thought_fixture(%{echoes: [%{platform: "bluesky", state: :failed}]})
      thought = thought_fixture(%{follows: earlier, echoes: [%{platform: "bluesky"}]})

      stub_bluesky(:ok, %{
        "/xrpc/com.atproto.repo.getRecord" => fn _conn -> flunk("looked it up") end
      })

      assert run(Repo.get_by!(Echo, thought_id: thought.id)) == :ok
      assert_received {:apply_writes, %{"writes" => [write]}}
      refute Map.has_key?(write["value"], "reply")
    end

    test "a follow-up waits for another try when the post it follows can't be looked up" do
      earlier =
        thought_fixture(%{
          echoes: [
            %{
              platform: "bluesky",
              state: :published,
              url: "https://bsky.app/profile/bf.lol/post/old",
              platform_id: "at://did:plc:jamie/app.bsky.feed.post/old"
            }
          ]
        })

      thought = thought_fixture(%{follows: earlier, echoes: [%{platform: "bluesky"}]})

      stub_bluesky(:ok, %{
        "/xrpc/com.atproto.repo.getRecord" => fn conn ->
          conn |> Plug.Conn.put_status(502) |> Req.Test.json(%{})
        end
      })

      assert {:error, "Couldn't find the post it follows up on" <> _} =
               run(Repo.get_by!(Echo, thought_id: thought.id))

      refute_received {:apply_writes, _body}
    end

    test "tells subscribers as its state changes" do
      stub_bluesky(:ok)
      echo = echo_fixture(%{body: "Hello."})
      BrilliantFantastic.Thoughts.subscribe_echoes()

      assert run(echo) == :ok

      assert_received {:echo_changed, %Echo{id: id, state: :sending}} when id == echo.id
      assert_received {:echo_changed, %Echo{id: id, state: :published}} when id == echo.id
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

    test "puts photos on the first post, with alt text, instead of the link card" do
      jpeg = Image.new!(40, 30, color: :green) |> Image.write!(:memory, suffix: ".jpg")
      test = self()

      Req.Test.stub(Media, fn conn ->
        send(test, {:read, conn.request_path})
        Plug.Conn.send_resp(conn, 200, jpeg)
      end)

      stub_bluesky(:ok, %{
        "/xrpc/com.atproto.repo.uploadBlob" => fn conn ->
          assert Plug.Conn.get_req_header(conn, "content-type") == ["image/jpeg"]
          {:ok, ^jpeg, conn} = Plug.Conn.read_body(conn)
          send(test, :uploaded)
          Req.Test.json(conn, %{"blob" => %{"$type" => "blob", "size" => byte_size(jpeg)}})
        end
      })

      echo =
        echo_fixture(%{
          body: "Two views. https://example.com/post\n---\nMore.",
          link_card: %{url: "https://example.com/post", title: "A post"},
          images: [
            %{key: "thoughts/photos/a.jpg", alt: "Hills", width: 40, height: 30},
            %{key: "thoughts/photos/b.jpg", alt: "Sea"}
          ]
        })

      assert run(echo) == :ok
      assert_received {:apply_writes, %{"writes" => [%{"value" => first}, %{"value" => second}]}}

      assert first["text"] =~ "https://example.com/post"
      assert [%{"features" => [%{"uri" => "https://example.com/post"}]}] = first["facets"]
      refute Map.has_key?(second, "embed")

      assert %{"$type" => "app.bsky.embed.images", "images" => [hills, sea]} = first["embed"]
      assert hills["alt"] == "Hills"
      assert hills["aspectRatio"] == %{"width" => 40, "height" => 30}
      assert hills["image"]["$type"] == "blob"
      assert sea["alt"] == "Sea"
      refute Map.has_key?(sea, "aspectRatio")

      assert_received {:read, "/thoughts/photos/a.jpg"}
      assert_received {:read, "/thoughts/photos/b.jpg"}
    end

    test "after an unclear result, uploads the photos again before sending again" do
      jpeg = Image.new!(40, 30, color: :green) |> Image.write!(:memory, suffix: ".jpg")
      Req.Test.stub(Media, &Plug.Conn.send_resp(&1, 200, jpeg))
      test = self()

      upload = fn conn ->
        send(test, :uploaded)
        Req.Test.json(conn, %{"blob" => %{"$type" => "blob", "size" => byte_size(jpeg)}})
      end

      stub_bluesky(500, %{"/xrpc/com.atproto.repo.uploadBlob" => upload})

      echo =
        echo_fixture(%{body: "A view.", images: [%{key: "thoughts/photos/a.jpg", alt: "Hills"}]})

      {:error, _message} = run(echo)
      assert_received :uploaded
      assert_received {:apply_writes, first_request}

      stub_bluesky(:ok, %{"/xrpc/com.atproto.repo.uploadBlob" => upload})
      assert run(echo, attempt: 2) == :ok

      assert_received :uploaded
      assert_received {:apply_writes, ^first_request}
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

  describe "a LinkedIn Echo" do
    setup do
      linkedin_connection_fixture()
      :ok
    end

    @urn "urn:li:share:7000000000000000001"

    # Stubs LinkedIn: every post is sent to the test as {:post, body} and
    # answered by `answer`: :ok, a status, or a function of the conn.
    defp stub_linkedin(answer, routes \\ %{}) do
      test = self()

      Req.Test.stub(LinkedIn, fn conn ->
        case {conn.method, conn.request_path, routes[conn.request_path]} do
          {_method, _path, route} when is_function(route) ->
            route.(conn)

          {"POST", "/rest/posts", nil} ->
            {:ok, body, conn} = Plug.Conn.read_body(conn)
            send(test, {:post, Jason.decode!(body), conn.req_headers})
            answer_post(conn, answer)
        end
      end)
    end

    defp answer_post(conn, :ok) do
      conn |> Plug.Conn.put_resp_header("x-restli-id", @urn) |> Plug.Conn.send_resp(201, "")
    end

    defp answer_post(conn, status) when is_integer(status) do
      conn
      |> Plug.Conn.put_status(status)
      |> Req.Test.json(%{"message" => "Nope", "status" => status})
    end

    defp answer_post(conn, fun) when is_function(fun), do: fun.(conn)

    test "goes out as one post, escaped for LinkedIn, with its hashtags linked" do
      stub_linkedin(:ok)
      echo = echo_fixture(%{body: "Hello (world) #elixir\n---\nMore."}, "linkedin")

      assert run(echo) == :ok

      assert_received {:post, post, headers}
      assert {"linkedin-version", "202611"} in headers
      assert {"x-restli-protocol-version", "2.0.0"} in headers
      assert {"authorization", "Bearer linkedin-token"} in headers

      assert post == %{
               "author" => "urn:li:person:abc123",
               "commentary" => "Hello \\(world\\) {hashtag|\\#|elixir}\n\nMore.",
               "visibility" => "PUBLIC",
               "distribution" => %{
                 "feedDistribution" => "MAIN_FEED",
                 "targetEntities" => [],
                 "thirdPartyDistributionChannels" => []
               },
               "lifecycleState" => "PUBLISHED",
               "isReshareDisabledByAuthor" => false
             }

      echo = Repo.get!(Echo, echo.id)
      assert echo.state == :published
      assert echo.platform_id == @urn
      assert echo.url == "https://www.linkedin.com/feed/update/#{@urn}/"
      assert echo.response == %{"status" => 201, "x-restli-id" => @urn}
      assert [%{record: %{"commentary" => _}}] = echo.parts
    end

    @comment "urn:li:comment:(urn:li:activity:7000000000000000009,7000000000000000010)"
    @comments_path "/rest/socialActions/urn%3Ali%3Ashare%3A7000000000000000001/comments"

    defp on_linkedin(attrs \\ %{}, echo \\ %{}) do
      thought_fixture(
        Map.put(attrs, :echoes, [
          Map.merge(
            %{
              platform: "linkedin",
              state: :published,
              platform_id: @urn,
              url: "https://www.linkedin.com/feed/update/#{@urn}/"
            },
            echo
          )
        ])
      )
    end

    defp follow_up_echo(earlier, attrs \\ %{}) do
      thought =
        thought_fixture(Map.merge(%{follows: earlier, echoes: [%{platform: "linkedin"}]}, attrs))

      Repo.get_by!(Echo, thought_id: thought.id)
    end

    defp comment_route(answer \\ :ok) do
      test = self()

      fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(test, {:comment, conn.method, Jason.decode!(body)})

        case answer do
          :ok ->
            conn
            |> Plug.Conn.put_status(201)
            |> Req.Test.json(%{"id" => "7000000000000000010", "commentUrn" => @comment})

          status ->
            conn |> Plug.Conn.put_status(status) |> Req.Test.json(%{"message" => "Not allowed"})
        end
      end
    end

    test "a follow-up is a plain-text comment on the Thought it follows, with every link kept" do
      allow_comments()
      echo = follow_up_echo(on_linkedin(), %{body: "Fixed (finally): https://example.com"})
      stub_linkedin(:ok, %{@comments_path => comment_route()})

      assert run(echo) == :ok

      assert_received {:comment, "POST", comment}

      assert comment == %{
               "actor" => "urn:li:person:abc123",
               "object" => @urn,
               "message" => %{"text" => "Fixed (finally): https://example.com"}
             }

      refute_received {:post, _post, _headers}

      echo = Repo.get!(Echo, echo.id)
      assert echo.state == :published
      assert echo.platform_id == @comment

      assert echo.url ==
               "https://www.linkedin.com/feed/update/#{@urn}/?commentUrn=" <>
                 URI.encode_www_form(@comment)

      assert [%{record: %{"object" => @urn}}] = echo.parts
    end

    test "a follow-up to a follow-up comments on the first post of the chain" do
      allow_comments()
      first = on_linkedin()

      second =
        on_linkedin(%{follows: first}, %{
          platform_id: @comment,
          parts: [%{record: %{"object" => @urn}}]
        })

      echo = follow_up_echo(second)
      stub_linkedin(:ok, %{@comments_path => comment_route()})

      assert run(echo) == :ok
      assert_received {:comment, "POST", %{"object" => @urn}}
    end

    test "a follow-up with photos links back to the Thought, without uploading them" do
      allow_comments()

      echo =
        follow_up_echo(on_linkedin(), %{
          body: "Look.",
          images: [%{key: "thoughts/photos/x.jpg", alt: "A view"}]
        })

      thought = Repo.preload(echo, :thought).thought
      stub_linkedin(:ok, %{@comments_path => comment_route()})

      assert run(echo) == :ok
      assert_received {:comment, "POST", %{"message" => %{"text" => text}}}

      assert text ==
               "Look.\n\n" <>
                 BrilliantFantasticWeb.Endpoint.url() <> "/thoughts/#{thought.number}"
    end

    test "a refused comment fails, saying LinkedIn may need reconnecting" do
      allow_comments()
      echo = follow_up_echo(on_linkedin())
      stub_linkedin(:ok, %{@comments_path => comment_route(403)})

      assert {:cancel, _message} = run(echo)

      echo = Repo.get!(Echo, echo.id)
      assert echo.state == :failed
      assert echo.last_error =~ "Reconnect LinkedIn to allow comments"
      assert echo.parts == []
    end

    defp allow_comments do
      BrilliantFantastic.Connections.get_connection(:linkedin)
      |> Ecto.Changeset.change(
        credentials: %{
          "access_token" => "linkedin-token",
          "scope" => "openid,profile,w_member_social,w_member_social_feed"
        }
      )
      |> Repo.update!()
    end

    test "until comments are allowed, a follow-up is a post that links back to the one it follows" do
      echo = follow_up_echo(on_linkedin(), %{body: "Fixed it."})
      stub_linkedin(:ok, %{@comments_path => fn _conn -> flunk("commented") end})

      assert run(echo) == :ok
      assert_received {:post, post, _headers}

      assert post["commentary"] ==
               "Fixed it.\n\nFollowing up on: https://www.linkedin.com/feed/update/urn:li:share:7000000000000000001/"
    end

    test "a follow-up to a Thought that isn't on LinkedIn is a post of its own" do
      earlier = thought_fixture(%{echoes: [%{platform: "linkedin", state: :failed}]})
      echo = follow_up_echo(earlier)
      stub_linkedin(:ok, %{@comments_path => fn _conn -> flunk("commented") end})

      assert run(echo) == :ok
      assert_received {:post, _post, _headers}
    end

    # Answers LinkedIn's image upload for each photo: initializeUpload
    # hands out urn:li:image:photo-1, -2… in order, each upload is sent to
    # the test, and each image's status is `status`.
    defp image_routes(status \\ "AVAILABLE") do
      test = self()
      counter = :counters.new(1, [])

      %{
        "/rest/images" => fn conn ->
          :counters.add(counter, 1, 1)
          n = :counters.get(counter, 1)

          Req.Test.json(conn, %{
            "value" => %{
              "uploadUrl" => "https://www.linkedin.com/dms-uploads/photo-#{n}",
              "image" => "urn:li:image:photo-#{n}"
            }
          })
        end,
        "/dms-uploads/photo-1" => &uploaded(&1, test),
        "/dms-uploads/photo-2" => &uploaded(&1, test),
        "/rest/images/urn%3Ali%3Aimage%3Aphoto-1" => &Req.Test.json(&1, %{"status" => status}),
        "/rest/images/urn%3Ali%3Aimage%3Aphoto-2" => &Req.Test.json(&1, %{"status" => status})
      }
    end

    defp uploaded(conn, test) do
      {:ok, bytes, conn} = Plug.Conn.read_body(conn)
      send(test, {:uploaded, conn.request_path, bytes})
      Plug.Conn.send_resp(conn, 201, "")
    end

    defp stub_photos do
      jpeg = Image.new!(40, 30, color: :green) |> Image.write!(:memory, suffix: ".jpg")
      Req.Test.stub(Media, &Plug.Conn.send_resp(&1, 200, jpeg))
      jpeg
    end

    test "one photo makes an image post, with its alt text, instead of an article" do
      jpeg = stub_photos()
      stub_linkedin(:ok, image_routes())

      echo =
        echo_fixture(
          %{
            body: "A view. https://example.com/post",
            link_card: %{url: "https://example.com/post", title: "A post"},
            images: [%{key: "thoughts/photos/a.jpg", alt: "Hills"}]
          },
          "linkedin"
        )

      assert run(echo) == :ok

      assert_received {:uploaded, "/dms-uploads/photo-1", ^jpeg}
      assert_received {:post, post, _headers}

      assert post["content"] == %{
               "media" => %{"id" => "urn:li:image:photo-1", "altText" => "Hills"}
             }

      assert post["commentary"] =~ "https://example.com/post"
    end

    test "two or more photos make a multi-image post, in order" do
      stub_photos()
      stub_linkedin(:ok, image_routes())

      echo =
        echo_fixture(
          %{
            body: "Two views.",
            images: [
              %{key: "thoughts/photos/a.jpg", alt: "Hills"},
              %{key: "thoughts/photos/b.jpg", alt: "Sea"}
            ]
          },
          "linkedin"
        )

      assert run(echo) == :ok

      assert_received {:post, post, _headers}

      assert post["content"] == %{
               "multiImage" => %{
                 "images" => [
                   %{"id" => "urn:li:image:photo-1", "altText" => "Hills"},
                   %{"id" => "urn:li:image:photo-2", "altText" => "Sea"}
                 ]
               }
             }
    end

    test "tries again, without posting, when LinkedIn can't process a photo" do
      stub_photos()
      stub_linkedin(:ok, image_routes("PROCESSING_FAILED"))

      echo =
        echo_fixture(
          %{body: "A view.", images: [%{key: "thoughts/photos/a.jpg", alt: "Hills"}]},
          "linkedin"
        )

      assert {:error, "LinkedIn couldn't process a photo"} = run(echo)
      refute_received {:post, _post, _headers}
      assert %{state: :pending, parts: []} = Repo.get!(Echo, echo.id)
    end

    test "turns a link card into an article, with its image uploaded as a JPEG" do
      webp = Image.new!(4, 4, color: :white) |> Image.write!(:memory, suffix: ".webp")
      Req.Test.stub(Media, fn conn -> Plug.Conn.send_resp(conn, 200, webp) end)
      test = self()

      stub_linkedin(:ok, %{
        "/rest/images" => fn conn ->
          assert conn.query_params == %{"action" => "initializeUpload"}
          {:ok, body, conn} = Plug.Conn.read_body(conn)

          assert Jason.decode!(body) == %{
                   "initializeUploadRequest" => %{"owner" => "urn:li:person:abc123"}
                 }

          Req.Test.json(conn, %{
            "value" => %{
              "uploadUrl" => "https://www.linkedin.com/dms-uploads/upload-here",
              "image" => "urn:li:image:card"
            }
          })
        end,
        "/dms-uploads/upload-here" => fn conn ->
          assert conn.method == "PUT"
          {:ok, bytes, conn} = Plug.Conn.read_body(conn)
          send(test, {:uploaded, bytes})
          Plug.Conn.send_resp(conn, 201, "")
        end,
        "/rest/images/urn%3Ali%3Aimage%3Acard" => fn conn ->
          Req.Test.json(conn, %{"status" => "AVAILABLE"})
        end
      })

      echo =
        echo_fixture(
          %{
            body: "Worth a read.\n\nhttps://example.com/post",
            link_card: %{
              url: "https://example.com/post",
              title: "A post",
              description: "About things",
              image_key: "thoughts/cards/card.webp"
            }
          },
          "linkedin"
        )

      assert run(echo) == :ok

      assert_received {:uploaded, <<0xFF, 0xD8, _rest::binary>>}
      assert_received {:post, post, _headers}
      assert post["commentary"] == "Worth a read."

      assert post["content"] == %{
               "article" => %{
                 "source" => "https://example.com/post",
                 "title" => "A post",
                 "description" => "About things",
                 "thumbnail" => "urn:li:image:card"
               }
             }
    end

    test "sends an article without a thumbnail when LinkedIn can't process the image" do
      webp = Image.new!(4, 4, color: :white) |> Image.write!(:memory, suffix: ".webp")
      Req.Test.stub(Media, fn conn -> Plug.Conn.send_resp(conn, 200, webp) end)

      stub_linkedin(:ok, %{
        "/rest/images" => fn conn ->
          Req.Test.json(conn, %{
            "value" => %{
              "uploadUrl" => "https://www.linkedin.com/up",
              "image" => "urn:li:image:x"
            }
          })
        end,
        "/up" => fn conn -> Plug.Conn.send_resp(conn, 201, "") end,
        "/rest/images/urn%3Ali%3Aimage%3Ax" => fn conn ->
          Req.Test.json(conn, %{"status" => "PROCESSING_FAILED"})
        end
      })

      echo =
        echo_fixture(
          %{
            body: "https://example.com/post",
            link_card: %{url: "https://example.com/post", image_key: "thoughts/cards/c.webp"}
          },
          "linkedin"
        )

      ExUnit.CaptureLog.capture_log(fn -> assert run(echo) == :ok end)

      assert_received {:post, %{"content" => %{"article" => article}}, _headers}
      assert article == %{"source" => "https://example.com/post", "title" => "example.com"}
    end

    test "tries again when LinkedIn answers that it couldn't post now" do
      stub_linkedin(429)
      echo = echo_fixture(%{body: "Hello."}, "linkedin")

      assert {:error, message} = run(echo)
      assert message =~ "429"
      assert %{state: :pending, parts: []} = Repo.get!(Echo, echo.id)

      stub_linkedin(:ok)
      assert run(echo, attempt: 2) == :ok
      assert %{state: :published, attempts: 2} = Repo.get!(Echo, echo.id)
    end

    test "fails after the last attempt" do
      stub_linkedin(503)
      echo = echo_fixture(%{body: "Hello."}, "linkedin")

      assert {:error, _message} = run(echo, attempt: 5, max_attempts: 5)

      assert %{state: :failed, last_error: "LinkedIn answered 503: Nope"} =
               Repo.get!(Echo, echo.id)
    end

    test "is uncertain when LinkedIn doesn't answer" do
      stub_linkedin(fn conn -> Req.Test.transport_error(conn, :timeout) end)
      echo = echo_fixture(%{body: "Hello."}, "linkedin")

      assert {:cancel, message} = run(echo)
      assert message =~ "may have posted"

      echo = Repo.get!(Echo, echo.id)
      assert echo.state == :uncertain
      assert echo.last_error == message
      assert [%{record: %{"commentary" => "Hello."}}] = echo.parts
    end

    test "is uncertain, without sending, when an earlier attempt stopped mid-send" do
      stub_linkedin(fn _conn -> flunk("sent again") end)
      echo = echo_fixture(%{body: "Hello."}, "linkedin")

      echo
      |> Echo.changeset(%{
        state: :sending,
        attempts: 1,
        parts: [%{record: %{"commentary" => "Hello."}}]
      })
      |> Repo.update!()

      assert {:cancel, _message} = run(echo, attempt: 2)
      assert %{state: :uncertain} = Repo.get!(Echo, echo.id)
    end

    test "fails at once when LinkedIn refuses the post" do
      stub_linkedin(422)
      echo = echo_fixture(%{body: "Hello."}, "linkedin")

      assert {:cancel, _message} = run(echo)

      assert %{state: :failed, last_error: "LinkedIn refused it (422): Nope", parts: []} =
               Repo.get!(Echo, echo.id)
    end

    test "fails at once as \"reconnect needed\" when the token no longer works" do
      stub_linkedin(401)
      echo = echo_fixture(%{body: "Hello."}, "linkedin")

      assert run(echo) == {:cancel, :reconnect_needed}
      assert %{state: :failed, last_error: "reconnect needed"} = Repo.get!(Echo, echo.id)
    end

    test "fails as \"reconnect needed\", without sending, when the token has expired" do
      Repo.delete_all(BrilliantFantastic.Connections.Connection)
      linkedin_connection_fixture(DateTime.add(DateTime.utc_now(), -1, :day))
      stub_linkedin(fn _conn -> flunk("no request expected") end)
      echo = echo_fixture(%{body: "Hello."}, "linkedin")

      assert run(echo) == {:cancel, :reconnect_needed}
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

  test "snoozes an Echo for a platform with no publisher" do
    echo = echo_fixture(%{body: "Hello."}, "instagram")

    assert run(echo) == {:snooze, 3600}
    assert %{state: :pending, attempts: 0} = Repo.get!(Echo, echo.id)
  end
end
