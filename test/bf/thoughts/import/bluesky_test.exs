defmodule BrilliantFantastic.Thoughts.Import.BlueskyTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Connections.AtProto
  alias BrilliantFantastic.Media.Tigris
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{Import, Thought, Workers}

  @did "did:plc:jamie"
  @thread_view "app.bsky.feed.defs#threadViewPost"

  setup do
    test = self()

    Req.Test.stub(Tigris, fn conn ->
      send(test, {:tigris, conn.method, conn.request_path})
      Plug.Conn.send_resp(conn, 200, "")
    end)

    Req.Test.stub(Import.Bluesky, fn conn ->
      send(test, {:download, conn.request_path})

      if String.contains?(conn.request_path, "broken"),
        do: Plug.Conn.send_resp(conn, 500, ""),
        else: Plug.Conn.send_resp(conn, 200, jpeg())
    end)

    :ok
  end

  defp jpeg, do: Image.new!(40, 30, color: :green) |> Image.write!(:memory, suffix: ".jpg")

  defp uri(key, did \\ @did), do: "at://#{did}/app.bsky.feed.post/#{key}"

  defp post(key, record \\ %{}, attrs \\ %{}) do
    Map.merge(
      %{
        "uri" => uri(key),
        "cid" => "cid-#{key}",
        "author" => %{"did" => @did, "handle" => "bf.lol", "displayName" => "BF"},
        "record" =>
          Map.merge(
            %{
              "$type" => "app.bsky.feed.post",
              "text" => "Post #{key}",
              "createdAt" => "2026-12-30T18:04:05.123Z"
            },
            record
          ),
        "indexedAt" => "2026-12-30T18:04:06.000Z"
      },
      attrs
    )
  end

  defp view(post, replies \\ []),
    do: %{"$type" => @thread_view, "post" => post, "replies" => replies}

  # Answers the AT Protocol calls: the thread, a video's blob, and handles.
  defp stub_bluesky(thread) do
    test = self()

    Req.Test.stub(AtProto, fn conn ->
      conn = Plug.Conn.fetch_query_params(conn)
      answer(conn.request_path, conn, thread, test)
    end)
  end

  defp answer("/xrpc/app.bsky.feed.getPostThread", conn, thread, test) do
    send(test, {:thread, conn.host, conn.query_params["uri"]})

    if thread == :not_found,
      do: conn |> Plug.Conn.put_status(400) |> Req.Test.json(%{"error" => "NotFound"}),
      else: Req.Test.json(conn, %{"thread" => thread})
  end

  defp answer("/xrpc/com.atproto.sync.getBlob", conn, _thread, test) do
    send(test, {:blob, conn.host, conn.query_params})
    Plug.Conn.send_resp(conn, 200, "video bytes")
  end

  defp answer("/xrpc/com.atproto.identity.resolveHandle", conn, _thread, _test) do
    case conn.query_params["handle"] do
      "bf.lol" -> Req.Test.json(conn, %{"did" => @did})
      "friend.example" -> Req.Test.json(conn, %{"did" => "did:plc:friend"})
      _ -> conn |> Plug.Conn.put_status(400) |> Req.Test.json(%{"error" => "InvalidRequest"})
    end
  end

  defp import!(address) do
    assert {:ok, %Thought{} = thought} = Thoughts.import_post(:bluesky, address)
    thought |> Repo.reload!() |> Repo.preload(:echoes)
  end

  describe "a single post" do
    setup do
      bluesky_connection_fixture()
      :ok
    end

    test "comes in with its links in full and a published Bluesky Echo" do
      text = "Read this: github.com/jwright/sp... and my site"
      start = byte_size("Read this: ")

      record = %{
        "text" => text,
        "facets" => [
          %{
            "index" => %{
              "byteStart" => start,
              "byteEnd" => start + byte_size("github.com/jwright/sp...")
            },
            "features" => [
              %{
                "$type" => "app.bsky.richtext.facet#link",
                "uri" => "https://github.com/jwright/spectre"
              }
            ]
          },
          %{
            "index" => %{"byteStart" => byte_size(text) - 7, "byteEnd" => byte_size(text)},
            "features" => [
              %{"$type" => "app.bsky.richtext.facet#link", "uri" => "https://bf.lol"}
            ]
          }
        ]
      }

      stub_bluesky(view(post("3abc", record)))
      number = Thoughts.next_number()

      thought = import!("https://bsky.app/profile/bf.lol/post/3abc")

      assert_received {:thread, "public.api.bsky.app",
                       "at://did:plc:jamie/app.bsky.feed.post/3abc"}

      assert thought.number == number

      assert thought.body ==
               "Read this: https://github.com/jwright/spectre and my site (https://bf.lol)"

      assert thought.published_at == ~U[2026-12-30 18:04:05Z]
      assert thought.follows_id == nil

      assert [echo] = thought.echoes
      assert echo.platform == "bluesky"
      assert echo.state == :published
      assert echo.url == "https://bsky.app/profile/bf.lol/post/3abc"
      assert echo.platform_id == uri("3abc")
      assert [%{key: "3abc", uri: uri, cid: "cid-3abc", record: %{"text" => ^text}}] = echo.parts
      assert uri == uri("3abc")

      refute_enqueued(worker: Workers.Echo)
    end

    test "can be given by its AT URI, or with the account's DID in the address" do
      stub_bluesky(view(post("3abc")))
      assert %{body: "Post 3abc"} = import!(uri("3abc"))

      stub_bluesky(view(post("3def")))
      assert %{body: "Post 3def"} = import!("https://bsky.app/profile/#{@did}/post/3def")
    end

    test "comes in with its photos, stored with their alt text and size" do
      embed = %{
        "$type" => "app.bsky.embed.images#view",
        "images" => [
          %{"fullsize" => "https://cdn.bsky.app/img/one@jpeg", "alt" => "A bowl of snacks"},
          %{"fullsize" => "https://cdn.bsky.app/img/two@jpeg", "alt" => ""}
        ]
      }

      stub_bluesky(view(post("3abc", %{}, %{"embed" => embed})))

      thought = import!("https://bsky.app/profile/bf.lol/post/3abc")

      assert [first, second] = thought.images
      assert first.alt == "A bowl of snacks"
      assert second.alt == ""
      assert first.key =~ ~r"\Athoughts/photos/[0-9a-f-]{36}\.jpg\z"
      assert {first.width, first.height} == {40, 30}

      assert_received {:download, "/img/one@jpeg"}
      assert_received {:tigris, "PUT", "/media.bf.lol/" <> key}
      assert key in [first.key, second.key]
      assert_received {:tigris, "PUT", "/uploads.bf.lol/thoughts/photos/" <> _original}
    end

    test "comes in with a gallery's photos and their alt text" do
      embed = %{
        "$type" => "app.bsky.embed.gallery#view",
        "items" => [
          %{
            "$type" => "app.bsky.embed.gallery#viewImage",
            "thumbnail" => "https://cdn.bsky.app/img/one-thumb@jpeg",
            "fullsize" => "https://cdn.bsky.app/img/one@jpeg",
            "alt" => "A bowl of snacks",
            "aspectRatio" => %{"width" => 4, "height" => 3}
          },
          %{"$type" => "app.bsky.embed.gallery#viewSomethingNew", "fullsize" => "x"},
          %{
            "$type" => "app.bsky.embed.gallery#viewImage",
            "thumbnail" => "https://cdn.bsky.app/img/two-thumb@jpeg",
            "fullsize" => "https://cdn.bsky.app/img/two@jpeg",
            "alt" => "",
            "aspectRatio" => %{"width" => 4, "height" => 3}
          }
        ]
      }

      stub_bluesky(view(post("3abc", %{}, %{"embed" => embed})))

      thought = import!("https://bsky.app/profile/bf.lol/post/3abc")

      assert Enum.map(thought.images, & &1.alt) == ["A bowl of snacks", ""]
      assert_received {:download, "/img/one@jpeg"}
      assert_received {:download, "/img/two@jpeg"}
      refute_received {:download, "x"}
    end

    test "comes in with its link card, the card's image copied" do
      embed = %{
        "$type" => "app.bsky.embed.external#view",
        "external" => %{
          "uri" => "https://www.youtube.com/watch?v=test",
          "title" => "A teaser",
          "description" => "YouTube video",
          "thumb" => "https://cdn.bsky.app/img/card@jpeg"
        }
      }

      stub_bluesky(view(post("3abc", %{}, %{"embed" => embed})))

      thought = import!("https://bsky.app/profile/bf.lol/post/3abc")

      assert %{url: "https://www.youtube.com/watch?v=test", title: "A teaser"} = thought.link_card
      assert thought.link_card.description == "YouTube video"
      assert thought.link_card.image_key =~ ~r"\Athoughts/cards/[0-9a-f]{32}\.webp\z"
    end

    test "comes in with the post it quotes, its avatar and image copied" do
      quoted = %{
        "$type" => "app.bsky.embed.record#viewRecord",
        "uri" => "at://did:plc:news/app.bsky.feed.post/3news",
        "author" => %{
          "did" => "did:plc:news",
          "handle" => "news.example",
          "displayName" => "News",
          "avatar" => "https://cdn.bsky.app/img/avatar@jpeg"
        },
        "value" => %{"text" => "Breaking", "createdAt" => "2026-12-29T08:00:00.000Z"},
        "embeds" => [
          %{
            "$type" => "app.bsky.embed.images#view",
            "images" => [%{"fullsize" => "https://cdn.bsky.app/img/quoted@jpeg", "alt" => ""}]
          }
        ]
      }

      embed = %{"$type" => "app.bsky.embed.record#view", "record" => quoted}
      stub_bluesky(view(post("3abc", %{}, %{"embed" => embed})))

      thought = import!("https://bsky.app/profile/bf.lol/post/3abc")

      assert thought.quote.url == "https://bsky.app/profile/news.example/post/3news"
      assert thought.quote.name == "News"
      assert thought.quote.handle == "news.example"
      assert thought.quote.text == "Breaking"
      assert thought.quote.published_at == ~U[2026-12-29 08:00:00Z]
      assert thought.quote.avatar_key =~ ~r"\Athoughts/avatars/.+\.webp\z"
      assert thought.quote.image_key =~ ~r"\Athoughts/quotes/.+\.webp\z"
      assert thought.quote.image_alt == "From the post by News"
      refute thought.quote.video
    end

    test "comes in with its video and poster, the video read from the account's PDS" do
      embed = %{
        "$type" => "app.bsky.embed.video#view",
        "cid" => "bafyvideo",
        "playlist" => "https://video.bsky.app/watch/playlist.m3u8",
        "thumbnail" => "https://video.bsky.app/watch/thumbnail.jpg",
        "alt" => "A short demo"
      }

      stub_bluesky(view(post("3abc", %{}, %{"embed" => embed})))

      thought = import!("https://bsky.app/profile/bf.lol/post/3abc")

      assert_received {:blob, "pds.example.com", %{"did" => @did, "cid" => "bafyvideo"}}
      assert thought.video.alt == "A short demo"
      assert thought.video.key =~ ~r"\Athoughts/videos/[0-9a-f-]{36}\.mp4\z"
      assert thought.video.poster_key == String.replace_suffix(thought.video.key, ".mp4", ".jpg")
      key = thought.video.key
      assert_received {:tigris, "PUT", "/media.bf.lol/" <> ^key}
    end

    test "saves nothing when a photo can't be copied, and says which" do
      embed = %{
        "$type" => "app.bsky.embed.images#view",
        "images" => [
          %{"fullsize" => "https://cdn.bsky.app/img/one@jpeg", "alt" => ""},
          %{"fullsize" => "https://cdn.bsky.app/img/broken@jpeg", "alt" => ""}
        ]
      }

      stub_bluesky(view(post("3abc", %{}, %{"embed" => embed})))

      assert {:error, message} =
               Thoughts.import_post(:bluesky, "https://bsky.app/profile/bf.lol/post/3abc")

      assert message =~ "photo 2 of 2"
      assert Repo.aggregate(Thought, :count) == 0

      # The first photo, already copied, is deleted again.
      assert_received {:tigris, "PUT", "/media.bf.lol/" <> key}
      assert_received {:tigris, "DELETE", "/media.bf.lol/" <> ^key}
      assert_received {:tigris, "DELETE", "/uploads.bf.lol/" <> _original}
    end
  end

  describe "a thread" do
    setup do
      bluesky_connection_fixture()
      :ok
    end

    test "of an admin's own replies comes in as one Thought, a part per post" do
      friend =
        post("3zzz", %{"text" => "Nice"}, %{
          "author" => %{"did" => "did:plc:friend", "handle" => "friend.example"}
        })

      later = post("3ccc", %{"text" => "Also later", "createdAt" => "2026-12-30T19:00:00.000Z"})

      thread =
        view(post("3aaa", %{"text" => "One"}), [
          view(friend),
          view(later),
          view(post("3bbb", %{"text" => "Two"}), [view(post("3ddd", %{"text" => "Three"}))])
        ])

      stub_bluesky(thread)

      thought = import!("https://bsky.app/profile/bf.lol/post/3aaa")

      assert thought.body == "One\n---\nTwo\n---\nThree"
      assert [echo] = thought.echoes
      assert Enum.map(echo.parts, & &1.key) == ["3aaa", "3bbb", "3ddd"]
      assert List.last(echo.parts).uri == uri("3ddd")
      assert echo.platform_id == uri("3aaa")
      refute_enqueued(worker: Workers.Echo)
    end

    test "is refused from a post partway down, asking for the first" do
      reply = %{"parent" => %{"uri" => uri("3aaa")}, "root" => %{"uri" => uri("3aaa")}}
      stub_bluesky(view(post("3bbb", %{"reply" => reply})))

      assert {:error, message} = Thoughts.import_post(:bluesky, uri("3bbb"))
      assert message =~ "first post"
    end
  end

  describe "a reply" do
    setup do
      bluesky_connection_fixture()
      :ok
    end

    test "to a Thought's Bluesky post becomes a follow-up of the last Thought in its chain" do
      original =
        thought_fixture(%{
          echoes: [
            %{
              platform: "bluesky",
              state: :published,
              url: "https://bsky.app/profile/bf.lol/post/3one",
              platform_id: uri("3one"),
              parts: [%{key: "3one", uri: uri("3one")}, %{key: "3two", uri: uri("3two")}]
            }
          ]
        })

      follow_up = thought_fixture(%{follows: original})

      reply = %{"parent" => %{"uri" => uri("3two")}, "root" => %{"uri" => uri("3one")}}
      stub_bluesky(view(post("3new", %{"reply" => reply})))

      thought = import!("https://bsky.app/profile/bf.lol/post/3new")

      assert thought.follows_id == follow_up.id
      assert Enum.map(Thoughts.chain(thought), & &1.id) == [original.id, follow_up.id, thought.id]
      refute_enqueued(worker: Workers.Echo)
    end

    test "to someone else's post is refused" do
      reply = %{
        "parent" => %{"uri" => uri("3x", "did:plc:friend")},
        "root" => %{"uri" => uri("3x", "did:plc:friend")}
      }

      stub_bluesky(view(post("3new", %{"reply" => reply})))

      assert {:error, message} = Thoughts.import_post(:bluesky, uri("3new"))
      assert message =~ "someone else's post"
      assert Repo.aggregate(Thought, :count) == 0
    end
  end

  describe "refuses" do
    setup do
      bluesky_connection_fixture()
      stub_bluesky(view(post("3abc")))
      :ok
    end

    test "another account's post, by handle or DID" do
      assert {:error, message} =
               Thoughts.import_post(:bluesky, "https://bsky.app/profile/friend.example/post/3abc")

      assert message =~ "another account"

      assert {:error, ^message} =
               Thoughts.import_post(:bluesky, uri("3abc", "did:plc:friend"))

      refute_received {:thread, _host, _uri}
    end

    test "a post already on the site, as its first post or a part" do
      first =
        thought_fixture(%{
          echoes: [
            %{
              platform: "bluesky",
              state: :published,
              url: "https://bsky.app/x",
              platform_id: uri("3abc")
            }
          ]
        })

      assert {:error, message} = Thoughts.import_post(:bluesky, uri("3abc"))
      assert message == "Already on the site as Thought ##{first.number}."

      part =
        thought_fixture(%{
          echoes: [
            %{
              platform: "bluesky",
              state: :published,
              url: "https://bsky.app/y",
              platform_id: uri("3one"),
              parts: [%{key: "3one", uri: uri("3one")}, %{key: "3two", uri: uri("3two")}]
            }
          ]
        })

      assert {:error, message} = Thoughts.import_post(:bluesky, uri("3two"))
      assert message == "Already on the site as Thought ##{part.number}."
    end

    test "a post Bluesky can't find" do
      stub_bluesky(:not_found)

      assert {:error, message} = Thoughts.import_post(:bluesky, uri("3gone"))
      assert message =~ "Couldn't find that post"
    end

    test "an address that isn't a Bluesky post's" do
      for address <- [
            "",
            "https://example.com/profile/bf.lol/post/3abc",
            "https://bsky.app/profile/bf.lol"
          ] do
        assert {:error, message} = Thoughts.import_post(:bluesky, address)
        assert message =~ "isn't a Bluesky post's address"
      end
    end
  end

  test "without a Bluesky connection, the configured handle is the account" do
    stub_bluesky(view(post("3abc")))

    assert %{body: "Post 3abc"} = import!("https://bsky.app/profile/bf.lol/post/3abc")
  end
end
