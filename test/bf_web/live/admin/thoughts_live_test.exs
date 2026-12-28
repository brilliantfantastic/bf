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

      assert has_element?(lv, "#thoughts > li:first-child#thoughts-#{new.id}")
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
