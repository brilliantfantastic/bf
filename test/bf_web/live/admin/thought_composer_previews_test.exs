defmodule BrilliantFantasticWeb.Admin.ThoughtComposerPreviewsTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import BrilliantFantastic.ConnectionsFixtures

  alias BrilliantFantastic.Repo

  setup :register_and_log_in_user

  defp write(lv, body), do: lv |> form("#thought-form", thought: %{body: body}) |> render_change()

  test "the previews show the connected accounts' names and pictures", %{conn: conn} do
    bluesky_connection_fixture()
    |> Ecto.Changeset.change(
      display_name: "Brilliant Fantastic",
      avatar_url: "https://cdn.bsky.app/avatar.jpg"
    )
    |> Repo.update!()

    linkedin_connection_fixture()

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    write(lv, "Hello.")

    assert has_element?(lv, "#bluesky-split-1", "Brilliant Fantastic")
    assert has_element?(lv, "#linkedin-preview-post", "Hello.")

    lv |> form("#thought-form") |> render_submit()

    assert has_element?(lv, "#review-bluesky-1", "Brilliant Fantastic")
    assert has_element?(lv, "#review-bluesky-1", "@bf.lol")
    assert has_element?(lv, ~s|#review-bluesky-1 img[src="https://cdn.bsky.app/avatar.jpg"]|)
    assert has_element?(lv, "#review-linkedin-post", "Jamie Wright")
    assert has_element?(lv, "#review-linkedin-post .echo-avatar-initial", "J")
  end

  test "a long LinkedIn post folds behind see more", %{conn: conn} do
    linkedin_connection_fixture()

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    write(lv, "One\nTwo\nThree\nFour")

    assert has_element?(lv, "#linkedin-preview-see-more")

    lv |> form("#thought-form") |> render_submit()
    assert has_element?(lv, "#review-linkedin-see-more")
    assert has_element?(lv, "#review-linkedin-rest", "Four")
  end

  test "a short LinkedIn post shows whole", %{conn: conn} do
    linkedin_connection_fixture()

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    write(lv, "Short.")

    refute has_element?(lv, "#linkedin-preview-see-more")
  end
end
