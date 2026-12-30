defmodule BrilliantFantasticWeb.Admin.ThoughtsLiveTest do
  use BrilliantFantasticWeb.ConnCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import Phoenix.LiveViewTest
  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.{Echo, Workers}

  test "requires sign-in", %{conn: conn} do
    conn = get(conn, ~p"/admin/thoughts")
    assert redirected_to(conn) == ~p"/admin/login"
  end

  describe "signed in" do
    setup :register_and_log_in_user

    test "says when there are no Thoughts", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      assert has_element?(lv, "#logout-link")
      assert has_element?(lv, "#no-thoughts")
      assert has_element?(lv, "#new-thought")
    end

    test "lists Thoughts with each Echo's state and a link to published ones", %{conn: conn} do
      thought =
        thought_fixture(%{
          body: "Ship it.",
          echoes: [
            %{
              platform: "bluesky",
              state: :published,
              url: "https://bsky.app/profile/bf.lol/post/abc"
            },
            %{platform: "linkedin", state: :failed, last_error: "reconnect needed"}
          ]
        })

      [bluesky, linkedin] = echoes(thought)
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      refute has_element?(lv, "#no-thoughts")
      assert has_element?(lv, "#thoughts-#{thought.id} [data-role=body]", "Ship it.")

      assert has_element?(
               lv,
               ~s|#thoughts-#{thought.id}-link[href="/thoughts/#{thought.number}"][target=_blank]|
             )

      assert has_element?(lv, ~s|#echo-#{bluesky.id}[data-state=published]|)

      assert has_element?(
               lv,
               ~s|#echo-#{bluesky.id}-link[href="https://bsky.app/profile/bf.lol/post/abc"]|
             )

      assert has_element?(lv, ~s|#echo-#{linkedin.id}[data-state=failed]|)
      assert has_element?(lv, "#echo-#{linkedin.id} [data-role=error]", "reconnect needed")
      assert has_element?(lv, "#echo-#{linkedin.id}-retry")
      refute has_element?(lv, "#echo-#{bluesky.id}-retry")
    end

    test "each Thought has a link to follow it up", %{conn: conn} do
      thought = thought_fixture()
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      assert has_element?(
               lv,
               ~s|#thoughts-#{thought.id}-follow-up[href="/admin/thoughts/new?follows=#{thought.number}"]|
             )
    end

    test "lists drafts first, each to open again or discard", %{conn: conn} do
      {:ok, draft} = Thoughts.save_draft(nil, %{body: "Not yet."})
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      assert has_element?(
               lv,
               ~s|#drafts-#{draft.id}-open[href="/admin/thoughts/new?draft=#{draft.id}"]|,
               "Not yet."
             )

      lv |> element("#drafts-#{draft.id}-discard") |> render_click()

      refute has_element?(lv, "#drafts-section")
      assert Thoughts.list_drafts() == []
    end

    test "Retry sends a failed Echo again", %{conn: conn} do
      thought = thought_fixture(%{echoes: [%{platform: "linkedin", state: :failed}]})
      [echo] = echoes(thought)
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      lv |> element("#echo-#{echo.id}-retry") |> render_click()

      assert has_element?(lv, ~s|#echo-#{echo.id}[data-state=pending]|)
      refute has_element?(lv, "#echo-#{echo.id}-retry")
      assert_enqueued(worker: Workers.Echo, args: %{echo_id: echo.id})
    end

    test "Send again sends an uncertain Echo again", %{conn: conn} do
      [echo] = uncertain_echo()
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      lv |> element("#echo-#{echo.id}-send-again") |> render_click()

      assert has_element?(lv, ~s|#echo-#{echo.id}[data-state=pending]|)
      assert_enqueued(worker: Workers.Echo, args: %{echo_id: echo.id})
    end

    test "It posted takes the post's address and publishes the Echo", %{conn: conn} do
      [echo] = uncertain_echo()
      url = "https://www.linkedin.com/feed/update/urn:li:share:7300000000000000000/"
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      refute has_element?(lv, "#echo-#{echo.id}-posted-form")
      lv |> element("#echo-#{echo.id}-posted") |> render_click()
      assert has_element?(lv, "#echo-#{echo.id}-posted-form")

      lv
      |> form("#echo-#{echo.id}-posted-form", echo: %{url: "https://bsky.app/x"})
      |> render_submit()

      assert has_element?(lv, "#echo-#{echo.id}-posted-form", "isn't a linkedin.com address")

      lv |> form("#echo-#{echo.id}-posted-form", echo: %{url: url}) |> render_submit()

      refute has_element?(lv, "#echo-#{echo.id}-posted-form")
      assert has_element?(lv, ~s|#echo-#{echo.id}[data-state=published]|)
      assert has_element?(lv, ~s|#echo-#{echo.id}-link[href="#{url}"]|)
      assert Repo.reload!(echo).platform_id == "urn:li:share:7300000000000000000"
      refute_enqueued(worker: Workers.Echo)
    end

    test "Cancel closes the It posted form", %{conn: conn} do
      [echo] = uncertain_echo()
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      lv |> element("#echo-#{echo.id}-posted") |> render_click()
      lv |> element("#echo-#{echo.id}-posted-form button", "Cancel") |> render_click()

      refute has_element?(lv, "#echo-#{echo.id}-posted-form")
      assert has_element?(lv, ~s|#echo-#{echo.id}[data-state=uncertain]|)
    end

    test "keeps up as an Echo's job runs", %{conn: conn} do
      thought = thought_fixture(%{echoes: [%{platform: "bluesky"}]})
      [echo] = echoes(thought)
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      assert has_element?(lv, ~s|#echo-#{echo.id}[data-state=pending]|)

      echo
      |> Echo.changeset(%{state: :published, url: "https://bsky.app/profile/bf.lol/post/abc"})
      |> Repo.update!()
      |> Thoughts.broadcast_echo()

      assert has_element?(lv, ~s|#echo-#{echo.id}[data-state=published]|)
      assert has_element?(lv, "#echo-#{echo.id}-link")
    end

    test "Delete takes a Thought down and starts deleting its Echoes", %{conn: conn} do
      thought =
        thought_fixture(%{
          echoes: [%{platform: "bluesky", state: :published, url: "https://bsky.app/x"}]
        })

      [echo] = echoes(thought)
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      lv |> element("#thoughts-#{thought.id}-delete") |> render_click()

      assert Repo.reload!(thought).deleted_at
      assert_enqueued(worker: Workers.DeleteEcho, args: %{echo_id: echo.id})
      assert has_element?(lv, ~s|#thoughts-#{thought.id}[data-deleted]|)
      assert has_element?(lv, "#thoughts-#{thought.id}-deleted")
      refute has_element?(lv, "#thoughts-#{thought.id}-link")
      refute has_element?(lv, "#thoughts-#{thought.id}-delete")
      assert has_element?(lv, ~s|#echo-#{echo.id}[data-state=deleting]|)
    end

    test "a deleted Thought leaves the list once its Echoes are deleted", %{conn: conn} do
      thought = thought_fixture(%{echoes: [%{platform: "bluesky", state: :deleting}]})
      Repo.update!(Ecto.Changeset.change(thought, deleted_at: DateTime.utc_now(:second)))
      [echo] = echoes(thought)
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      assert has_element?(lv, ~s|#thoughts-#{thought.id}[data-deleted]|)

      echo |> Echo.changeset(%{state: :deleted}) |> Repo.update!() |> Thoughts.broadcast_echo()

      refute has_element?(lv, "#thoughts-#{thought.id}")
    end

    test "a Thought with no Echoes leaves the list as soon as it's deleted", %{conn: conn} do
      thought = thought_fixture(%{})
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      lv |> element("#thoughts-#{thought.id}-delete") |> render_click()

      refute has_element?(lv, "#thoughts-#{thought.id}")
    end

    test "Delete on an Echo deletes just that Echo", %{conn: conn} do
      thought =
        thought_fixture(%{
          echoes: [%{platform: "bluesky", state: :published, url: "https://bsky.app/x"}]
        })

      [echo] = echoes(thought)
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      lv |> element("#echo-#{echo.id}-delete") |> render_click()

      assert has_element?(lv, ~s|#echo-#{echo.id}[data-state=deleting]|)
      refute has_element?(lv, "#echo-#{echo.id}-delete")
      refute Repo.reload!(thought).deleted_at
      assert_enqueued(worker: Workers.DeleteEcho, args: %{echo_id: echo.id})
    end

    test "an Echo that couldn't be deleted links to it and can be tried again", %{conn: conn} do
      thought =
        thought_fixture(%{
          echoes: [
            %{
              platform: "linkedin",
              state: :delete_failed,
              url: "https://www.linkedin.com/posts/x",
              last_error: "LinkedIn never said which post it is"
            }
          ]
        })

      [echo] = echoes(thought)
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      assert has_element?(lv, ~s|#echo-#{echo.id}-link[href="https://www.linkedin.com/posts/x"]|)
      assert has_element?(lv, "#echo-#{echo.id} [data-role=error]", "never said")

      lv |> element("#echo-#{echo.id}-delete-again") |> render_click()

      assert has_element?(lv, ~s|#echo-#{echo.id}[data-state=deleting]|)
      assert_enqueued(worker: Workers.DeleteEcho, args: %{echo_id: echo.id})
    end
  end

  describe "paging" do
    setup :register_and_log_in_user

    setup do
      thoughts = for number <- 1..30, do: thought_fixture(%{number: number})
      %{thoughts: Map.new(thoughts, &{&1.number, &1})}
    end

    test "shows the newest 25, and the rest as the list scrolls", %{conn: conn, thoughts: t} do
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      assert has_element?(lv, "#thoughts-#{t[30].id}")
      assert has_element?(lv, "#thoughts-#{t[6].id}")
      refute has_element?(lv, "#thoughts-#{t[5].id}")
      assert has_element?(lv, "#thoughts[phx-viewport-bottom=load_more]")

      lv |> element("#thoughts") |> render_hook("load_more", %{})

      assert has_element?(lv, "#thoughts-#{t[1].id}")
      refute has_element?(lv, "#load-more")
      refute has_element?(lv, "#thoughts[phx-viewport-bottom]")
    end

    test "Show older Thoughts loads the next page", %{conn: conn, thoughts: t} do
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      lv |> element("#load-more") |> render_click()

      assert has_element?(lv, "#thoughts-#{t[1].id}")
    end

    test "an Echo change on a page not loaded yet doesn't add its Thought", %{
      conn: conn,
      thoughts: t
    } do
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      send(lv.pid, {:echo_changed, %Echo{thought_id: t[1].id}})

      refute has_element?(lv, "#thoughts-#{t[1].id}")
    end

    test "a new Thought's Echo change puts it on top", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")
      new = thought_fixture(%{number: 31, echoes: [%{platform: "bluesky"}]})
      [echo] = echoes(new)

      Thoughts.broadcast_echo(echo)

      assert has_element?(lv, "#thoughts > li:first-child #thoughts-#{new.id}")
    end
  end

  describe "chains" do
    setup :register_and_log_in_user

    test "lists a follow-up indented under the first Thought of its chain", %{conn: conn} do
      first = thought_fixture(%{body: "It's broken."})
      other = thought_fixture(%{body: "Unrelated."})
      follow_up = thought_fixture(%{body: "Fixed it.", follows: first})

      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      assert has_element?(
               lv,
               "#thoughts > li:first-child#chains-#{first.id} #thoughts-#{first.id}"
             )

      assert has_element?(lv, "#chains-#{first.id} #thoughts-#{follow_up.id}.admin-follow-up")
      refute has_element?(lv, "#thoughts-#{first.id}.admin-follow-up")
      assert has_element?(lv, "#chains-#{other.id} #thoughts-#{other.id}")
    end

    test "a new follow-up's chain moves to the top", %{conn: conn} do
      first = thought_fixture(%{body: "It's broken."})
      _other = thought_fixture(%{body: "Unrelated."})

      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      follow_up =
        thought_fixture(%{body: "Fixed it.", follows: first, echoes: [%{platform: "bluesky"}]})

      [echo] = echoes(follow_up)
      send(lv.pid, {:echo_changed, echo})

      assert has_element?(
               lv,
               "#thoughts > li:first-child#chains-#{first.id} #thoughts-#{follow_up.id}"
             )
    end

    test "shows a Thought split with --- as one, with a rule between its parts", %{conn: conn} do
      thought = thought_fixture(%{body: "First part.\n---\nSecond part."})

      {:ok, lv, _html} = live(conn, ~p"/admin/thoughts")

      assert has_element?(lv, "#thoughts-#{thought.id}-link .thought-break")
      refute has_element?(lv, "#thoughts-#{thought.id}-link", "---")
    end
  end

  defp uncertain_echo do
    thought =
      thought_fixture(%{
        echoes: [%{platform: "linkedin", state: :uncertain, last_error: "LinkedIn took too long"}]
      })

    echoes(thought)
  end

  defp echoes(thought), do: Thoughts.get_with_echoes(thought.id).echoes
end
