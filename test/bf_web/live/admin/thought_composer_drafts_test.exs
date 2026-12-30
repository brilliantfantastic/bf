defmodule BrilliantFantasticWeb.Admin.ThoughtComposerDraftsTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts

  setup :register_and_log_in_user

  setup do
    bluesky_connection_fixture()
    linkedin_connection_fixture()
    :ok
  end

  test "saves a draft as it's written, at its own address", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    assert has_element?(lv, "#save-draft-button[disabled]")
    refute has_element?(lv, "#draft-saved")

    lv |> form("#thought-form", thought: %{body: "Half a thought"}) |> render_change()

    [draft] = Thoughts.list_drafts()
    assert draft.body == "Half a thought"
    assert_patch(lv, ~p"/admin/thoughts/new?draft=#{draft.id}")
    assert has_element?(lv, "#draft-saved")

    lv |> element("#toggle-linkedin") |> render_click()
    lv |> form("#thought-form", thought: %{body: "A whole thought"}) |> render_change()

    assert [%{id: id, body: "A whole thought"}] = Thoughts.list_drafts()
    assert id == draft.id
  end

  test "doesn't save an empty composer", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    lv |> element("#toggle-linkedin") |> render_click()

    assert Thoughts.list_drafts() == []
  end

  test "opens a draft where it was left", %{conn: conn} do
    earlier = thought_fixture(%{body: "The start."})

    {:ok, draft} =
      Thoughts.save_draft(nil, %{
        body: "Read this https://example.com/post",
        link_card: %{url: "https://example.com/post", title: "Example post"},
        platforms: ["linkedin"],
        follows_id: earlier.id
      })

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new?draft=#{draft.id}")

    assert has_element?(lv, "#thought-body", "Read this https://example.com/post")
    assert has_element?(lv, "#link-card", "Example post")
    assert has_element?(lv, ~s|#toggle-linkedin[aria-checked="true"]|)
    assert has_element?(lv, ~s|#toggle-bluesky[aria-checked="false"]|)
    assert has_element?(lv, "#following", "##{earlier.number}")
    assert has_element?(lv, "#draft-saved")
  end

  test "a draft whose Thought it followed was deleted opens as a new Thought", %{conn: conn} do
    earlier = thought_fixture()
    {:ok, draft} = Thoughts.save_draft(nil, %{body: "More.", follows_id: earlier.id})
    Repo.update!(Ecto.Changeset.change(earlier, deleted_at: DateTime.utc_now(:second)))

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new?draft=#{draft.id}")

    assert has_element?(lv, "#thought-body", "More.")
    refute has_element?(lv, "#following")
  end

  test "Save draft goes back to the list", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new")
    lv |> form("#thought-form", thought: %{body: "Later."}) |> render_change()

    {:ok, list, html} =
      lv |> element("#save-draft-button") |> render_click() |> follow_redirect(conn)

    assert html =~ "Draft saved."
    [draft] = Thoughts.list_drafts()
    assert has_element?(list, "#drafts-#{draft.id}-open", "Later.")
  end

  test "publishing a draft deletes it", %{conn: conn} do
    {:ok, draft} = Thoughts.save_draft(nil, %{body: "Done.", platforms: []})

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new?draft=#{draft.id}")
    lv |> form("#thought-form") |> render_submit()
    lv |> element("#confirm-button") |> render_click()

    assert [%{body: "Done."}] = Thoughts.list()
    assert Thoughts.list_drafts() == []
  end

  test "ignores a draft that isn't there", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new?draft=999999")
    assert has_element?(lv, "#thought-body", "")
    refute has_element?(lv, "#draft-saved")
  end
end
