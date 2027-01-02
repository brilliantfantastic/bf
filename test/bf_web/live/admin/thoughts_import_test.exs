defmodule BrilliantFantasticWeb.Admin.ThoughtsImportTest do
  use BrilliantFantasticWeb.ConnCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import Phoenix.LiveViewTest
  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Connections.AtProto
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.Workers

  setup :register_and_log_in_user

  setup do
    bluesky_connection_fixture()

    Req.Test.stub(AtProto, fn conn ->
      Req.Test.json(conn, %{
        "thread" => %{
          "$type" => "app.bsky.feed.defs#threadViewPost",
          "post" => %{
            "uri" => "at://did:plc:jamie/app.bsky.feed.post/3abc",
            "cid" => "cid-3abc",
            "author" => %{"did" => "did:plc:jamie", "handle" => "bf.lol"},
            "record" => %{
              "text" => "Posted on Bluesky first.",
              "createdAt" => "2026-12-30T18:04:05Z"
            }
          },
          "replies" => []
        }
      })
    end)

    :ok
  end

  defp open_form(conn) do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")
    refute has_element?(lv, "#import-bluesky-form")
    lv |> element("#import-bluesky") |> render_click()
    assert has_element?(lv, "#import-bluesky-form")
    lv
  end

  test "imports a post, says its number, and lists it", %{conn: conn} do
    lv = open_form(conn)

    lv
    |> form("#import-bluesky-form", import: %{url: "https://bsky.app/profile/bf.lol/post/3abc"})
    |> render_submit()

    [thought] = Thoughts.list()
    assert has_element?(lv, "#flash-info", "Imported as Thought ##{thought.number}.")

    assert has_element?(
             lv,
             "#thoughts-#{thought.id} [data-role=body]",
             "Posted on Bluesky first."
           )

    refute has_element?(lv, "#import-bluesky-form")
    refute_enqueued(worker: Workers.Echo)
  end

  test "shows why a post can't be imported next to the form", %{conn: conn} do
    thought =
      thought_fixture(%{
        echoes: [
          %{
            platform: "bluesky",
            state: :published,
            url: "https://bsky.app/profile/bf.lol/post/3abc",
            platform_id: "at://did:plc:jamie/app.bsky.feed.post/3abc"
          }
        ]
      })

    lv = open_form(conn)

    lv
    |> form("#import-bluesky-form", import: %{url: "https://bsky.app/profile/bf.lol/post/3abc"})
    |> render_submit()

    assert has_element?(
             lv,
             "#import-bluesky-form",
             "Already on the site as Thought ##{thought.number}."
           )

    assert length(Thoughts.list()) == 1
  end
end
