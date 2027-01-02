defmodule BrilliantFantastic.Thoughts.Workers.ImportBlueskyPostsTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures
  import ExUnit.CaptureLog

  alias BrilliantFantastic.Connections.AtProto
  alias BrilliantFantastic.Media.Tigris
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{Import, Thought, Workers}

  @did "did:plc:jamie"
  @thread_view "app.bsky.feed.defs#threadViewPost"

  setup do
    Req.Test.stub(Tigris, fn conn -> Plug.Conn.send_resp(conn, 200, "") end)

    Req.Test.stub(Import.Bluesky, fn conn ->
      if String.contains?(conn.request_path, "broken"),
        do: Plug.Conn.send_resp(conn, 500, ""),
        else: Plug.Conn.send_resp(conn, 200, jpeg())
    end)

    :ok
  end

  defp jpeg, do: Image.new!(40, 30, color: :green) |> Image.write!(:memory, suffix: ".jpg")

  defp run, do: perform_job(Workers.ImportBlueskyPosts, %{})

  defp uri(key, did \\ @did), do: "at://#{did}/app.bsky.feed.post/#{key}"

  defp ago(seconds),
    do: DateTime.utc_now() |> DateTime.add(-seconds, :second) |> DateTime.to_iso8601()

  # A post written 10 minutes ago, unless its record says otherwise.
  defp post(key, record \\ %{}, attrs \\ %{}) do
    Map.merge(
      %{
        "uri" => uri(key),
        "cid" => "cid-#{key}",
        "author" => %{"did" => @did, "handle" => "bf.lol"},
        "record" =>
          Map.merge(
            %{"$type" => "app.bsky.feed.post", "text" => "Post #{key}", "createdAt" => ago(600)},
            record
          ),
        "indexedAt" => ago(600)
      },
      attrs
    )
  end

  defp reply_to(parent),
    do: %{"reply" => %{"parent" => %{"uri" => parent}, "root" => %{"uri" => parent}}}

  defp item(post, attrs \\ %{}), do: Map.put(attrs, "post", post)

  defp view(post, replies \\ []),
    do: %{"$type" => @thread_view, "post" => post, "replies" => replies}

  # Answers getAuthorFeed with `feed` (newest first, as Bluesky does), and
  # getPostThread with the post's thread from `threads`, or the post alone.
  defp stub_bluesky(feed, threads \\ %{}) do
    test = self()

    Req.Test.stub(AtProto, fn conn ->
      conn = Plug.Conn.fetch_query_params(conn)
      answer(conn.request_path, conn, feed, threads, test)
    end)
  end

  defp answer("/xrpc/app.bsky.feed.getAuthorFeed", conn, feed, _threads, test) do
    send(test, {:feed, conn.host, conn.query_params})

    if feed == :down,
      do: conn |> Plug.Conn.put_status(502) |> Req.Test.json(%{"error" => "Down"}),
      else: Req.Test.json(conn, %{"feed" => feed})
  end

  defp answer("/xrpc/app.bsky.feed.getPostThread", conn, feed, threads, test) do
    uri = conn.query_params["uri"]
    send(test, {:thread, uri})
    post = Enum.find_value(feed, &(&1["post"]["uri"] == uri && &1["post"]))
    Req.Test.json(conn, %{"thread" => Map.get_lazy(threads, uri, fn -> view(post) end)})
  end

  defp thoughts, do: Thought |> Repo.all() |> Repo.preload(:echoes)

  describe "with a Bluesky connection" do
    setup do
      bluesky_connection_fixture()
      :ok
    end

    test "imports a new post, reading the account's posts from the AppView" do
      Thoughts.subscribe_echoes()
      stub_bluesky([item(post("3abc"))])

      assert :ok = run()

      assert_received {:feed, "public.api.bsky.app", params}
      assert params["actor"] == @did
      assert params["filter"] == "posts_and_author_threads"

      assert [thought] = thoughts()
      assert thought.body == "Post 3abc"

      assert [%{platform: "bluesky", state: :published, platform_id: platform_id}] =
               thought.echoes

      assert platform_id == uri("3abc")
      # Other tests broadcast on the same topic, so look for this Thought's.
      thought_id = thought.id
      assert_received {:echo_changed, %{thought_id: ^thought_id}}
    end

    test "imports oldest first, a thread's replies with its first post" do
      first = post("3aaa", %{"text" => "One", "createdAt" => ago(900)})
      second = post("3bbb", Map.merge(%{"text" => "Two"}, reply_to(uri("3aaa"))))
      later = post("3ccc", %{"text" => "Later", "createdAt" => ago(400)})

      stub_bluesky([item(later), item(second), item(first)], %{
        uri("3aaa") => view(first, [view(second)])
      })

      assert :ok = run()

      assert_received {:thread, thread_one}
      assert_received {:thread, thread_two}
      refute_received {:thread, _uri}
      assert [thread_one, thread_two] == [uri("3aaa"), uri("3ccc")]

      assert thoughts() |> Enum.map(& &1.body) |> Enum.sort() == ["Later", "One\n---\nTwo"]
    end

    test "skips posts the site has, as a Bluesky Echo's first post or part, in any state" do
      thought_fixture(%{
        echoes: [%{platform: "bluesky", state: :deleted, platform_id: uri("3old")}]
      })

      # The site's own Echo, sent with its posts' addresses saved first.
      thought_fixture(%{
        echoes: [
          %{
            platform: "bluesky",
            state: :pending,
            parts: [%{key: "3one", uri: uri("3one")}, %{key: "3two", uri: uri("3two")}]
          }
        ]
      })

      stub_bluesky([item(post("3old")), item(post("3one")), item(post("3two"))])

      assert :ok = run()

      refute_received {:thread, _uri}
      assert length(thoughts()) == 2
    end

    test "skips reposts and other accounts' posts" do
      friend =
        post("3fr", %{}, %{"author" => %{"did" => "did:plc:friend", "handle" => "f.example"}})

      repost = %{"$type" => "app.bsky.feed.defs#reasonRepost", "by" => %{"did" => @did}}

      stub_bluesky([
        item(friend, %{"reason" => repost}),
        item(post("3own"), %{"reason" => repost}),
        item(friend)
      ])

      assert :ok = run()

      refute_received {:thread, _uri}
      assert thoughts() == []
    end

    test "skips replies to others and within threads not on the site, and keeps quiet" do
      to_friend = post("3rf", reply_to(uri("3x", "did:plc:friend")))
      mid_thread = post("3mid", reply_to(uri("3gone")))

      stub_bluesky([item(to_friend), item(mid_thread)])

      log = capture_log(fn -> assert :ok = run() end)

      refute_received {:thread, _uri}
      assert thoughts() == []
      refute log =~ "[warning]"
      refute log =~ "[error]"
    end

    test "imports a reply to a Thought's Bluesky post as a follow-up" do
      original =
        thought_fixture(%{
          echoes: [
            %{
              platform: "bluesky",
              state: :published,
              url: "https://bsky.app/profile/bf.lol/post/3one",
              platform_id: uri("3one"),
              parts: [%{key: "3one", uri: uri("3one")}]
            }
          ]
        })

      stub_bluesky([item(post("3new", reply_to(uri("3one"))))])

      assert :ok = run()

      assert %Thought{follows_id: follows_id} =
               Enum.find(thoughts(), &(&1.body == "Post 3new"))

      assert follows_id == original.id
    end

    test "skips posts more than a day old, and posts under 3 minutes old" do
      old = post("3old", %{"createdAt" => ago(25 * 60 * 60)})
      new = post("3new", %{"createdAt" => ago(60)})

      stub_bluesky([item(new), item(old)])

      assert :ok = run()

      refute_received {:thread, _uri}
      assert thoughts() == []
    end

    test "logs a post that fails with its address, and still imports the rest" do
      embed = %{
        "$type" => "app.bsky.embed.images#view",
        "images" => [%{"fullsize" => "https://cdn.bsky.app/img/broken@jpeg", "alt" => ""}]
      }

      broken = post("3bad", %{"createdAt" => ago(900)}, %{"embed" => embed})

      stub_bluesky([item(post("3good")), item(broken)])

      log = capture_log(fn -> assert :ok = run() end)

      assert log =~ "https://bsky.app/profile/bf.lol/post/3bad"
      assert [%{body: "Post 3good"}] = thoughts()
    end

    test "fails when the account's posts can't be read" do
      stub_bluesky(:down)

      assert {:error, message} = run()
      assert message =~ "Couldn't read"
    end
  end

  test "does nothing without a Bluesky connection" do
    stub_bluesky([item(post("3abc"))])

    assert :ok = run()

    refute_received {:feed, _host, _params}
    assert thoughts() == []
  end

  test "runs every 5 minutes" do
    crontab =
      Application.fetch_env!(:bf, Oban)
      |> Keyword.fetch!(:plugins)
      |> Enum.find_value(fn
        {Oban.Plugins.Cron, opts} -> opts[:crontab]
        _plugin -> nil
      end)

    assert {"*/5 * * * *", Workers.ImportBlueskyPosts} in crontab
  end
end
