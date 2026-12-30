defmodule BrilliantFantasticWeb.Admin.ThoughtComposerReviewSwitchesTest do
  use BrilliantFantasticWeb.ConnCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import Phoenix.LiveViewTest
  import BrilliantFantastic.ConnectionsFixtures

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.Workers

  setup :register_and_log_in_user

  setup do
    bluesky_connection_fixture()
    linkedin_connection_fixture()
    :ok
  end

  defp review(conn, body) do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    lv |> form("#thought-form", thought: %{body: body}) |> render_change()
    lv |> form("#thought-form") |> render_submit()
    lv
  end

  test "a platform switched off in the review isn't echoed", %{conn: conn} do
    lv = review(conn, "Just words.")

    assert has_element?(lv, ~s|#review-switch-bluesky[aria-checked="true"]|)
    assert has_element?(lv, ~s|#review-switch-linkedin[aria-checked="true"]|)

    lv |> element("#review-switch-linkedin") |> render_click()

    assert has_element?(lv, ~s|#review-switch-linkedin[aria-checked="false"]|)
    assert has_element?(lv, "#review-linkedin-off")
    refute has_element?(lv, "#review-bluesky-off")

    {:ok, _lv, _html} =
      lv |> element("#confirm-button") |> render_click() |> follow_redirect(conn)

    [thought] = Thoughts.list()
    assert [%{platform: "bluesky"}] = Repo.all(Ecto.assoc(thought, :echoes))
    assert length(all_enqueued(worker: Workers.Echo)) == 1
  end

  test "a platform can be switched back on in the review", %{conn: conn} do
    lv = review(conn, "Just words.")

    lv |> element("#review-switch-bluesky") |> render_click()
    assert has_element?(lv, "#review-bluesky-off")

    lv |> element("#review-switch-bluesky") |> render_click()
    refute has_element?(lv, "#review-bluesky-off")
    assert has_element?(lv, "#review-bluesky-1")
  end

  test "switching on LinkedIn with a post too long for it holds publishing", %{conn: conn} do
    lv = review(conn, "Just words.")
    lv |> element("#review-switch-linkedin") |> render_click()

    lv |> element("#back-button") |> render_click()
    long = String.duplicate("word ", 700)
    lv |> form("#thought-form", thought: %{body: long}) |> render_change()
    lv |> form("#thought-form") |> render_submit()

    lv |> element("#review-switch-linkedin") |> render_click()

    assert has_element?(lv, "#review-linkedin-too-long")
    assert has_element?(lv, "#confirm-button[disabled]")

    lv |> element("#review-switch-linkedin") |> render_click()
    refute has_element?(lv, "#confirm-button[disabled]")
  end
end
