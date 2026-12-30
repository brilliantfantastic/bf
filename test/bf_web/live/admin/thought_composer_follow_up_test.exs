defmodule BrilliantFantasticWeb.Admin.ThoughtComposerFollowUpTest do
  use BrilliantFantasticWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import BrilliantFantastic.ConnectionsFixtures
  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Thoughts

  setup :register_and_log_in_user

  setup do
    bluesky_connection_fixture()
    :ok
  end

  defp on_bluesky(attrs \\ %{}) do
    thought_fixture(
      Map.put(attrs, :echoes, [
        %{
          platform: "bluesky",
          state: :published,
          url: "https://bsky.app/profile/bf.lol/post/abc",
          platform_id: "at://did:plc:jamie/app.bsky.feed.post/abc"
        }
      ])
    )
  end

  test "writes a follow-up to the last Thought in the chain, threaded on Bluesky", %{conn: conn} do
    first = on_bluesky(%{body: "It's broken."})
    last = on_bluesky(%{follows: first, body: "Still broken."})

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new?follows=#{first.number}")

    assert has_element?(lv, "#following", "Following up on ##{last.number}")
    assert has_element?(lv, "#following-chain > li:first-child#following-#{last.number}")
    assert has_element?(lv, "#following-chain > li:last-child#following-#{first.number}")
    assert has_element?(lv, "#following-#{first.number}", "It's broken.")

    lv |> form("#thought-form", thought: %{body: "Fixed it."}) |> render_change()
    assert has_element?(lv, "#bluesky-reply-note", "Replies to ##{last.number}")

    lv |> form("#thought-form") |> render_submit()
    assert has_element?(lv, "#review-bluesky-reply-note", "Replies to ##{last.number}")
    assert has_element?(lv, "#review-bluesky-parent", "Still broken.")
    assert has_element?(lv, "#review-site", "It's broken.")
    assert has_element?(lv, "#review-site", "Fixed it.")

    lv |> element("#confirm-button") |> render_click()

    [thought | _] = Thoughts.list()
    assert thought.body == "Fixed it."
    assert thought.follows_id == last.id
  end

  test "says a follow-up posts on its own when the Thought it follows isn't on Bluesky",
       %{conn: conn} do
    earlier = thought_fixture(%{echoes: [%{platform: "bluesky", state: :failed}]})

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new?follows=#{earlier.number}")
    lv |> form("#thought-form", thought: %{body: "More."}) |> render_change()

    assert has_element?(lv, "#bluesky-reply-note", "posts on its own")

    lv |> form("#thought-form") |> render_submit()
    assert has_element?(lv, "#review-site", "More.")
    refute has_element?(lv, "#review-bluesky-parent")
  end

  test "can be made a new Thought instead", %{conn: conn} do
    earlier = on_bluesky()

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new?follows=#{earlier.number}")
    lv |> element("#clear-follows") |> render_click()
    refute has_element?(lv, "#following")

    lv |> form("#thought-form", thought: %{body: "Unrelated."}) |> render_change()
    refute has_element?(lv, "#bluesky-reply-note")
    lv |> form("#thought-form") |> render_submit()
    lv |> element("#confirm-button") |> render_click()

    [thought | _] = Thoughts.list()
    assert thought.follows_id == nil
  end

  test "ignores a Thought that isn't there", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new?follows=999999")
    refute has_element?(lv, "#following")
  end

  defp on_linkedin do
    thought_fixture(%{
      echoes: [
        %{
          platform: "linkedin",
          state: :published,
          platform_id: "urn:li:share:7000000000000000001",
          url: "https://www.linkedin.com/feed/update/urn:li:share:7000000000000000001/"
        }
      ]
    })
  end

  test "on LinkedIn, until comments are allowed, a follow-up is a post that links back",
       %{conn: conn} do
    linkedin_connection_fixture()
    earlier = on_linkedin()

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new?follows=#{earlier.number}")
    lv |> form("#thought-form", thought: %{body: "More."}) |> render_change()
    refute has_element?(lv, "#platform-linkedin", "A comment")

    lv |> form("#thought-form") |> render_submit()
    assert has_element?(lv, "#review-linkedin-follow-note", "##{earlier.number}")

    assert has_element?(
             lv,
             "#review-linkedin",
             "Following up on: https://www.linkedin.com/feed/update/"
           )

    refute has_element?(lv, "#review-linkedin-comment-note")
  end

  test "on LinkedIn, a follow-up is a comment, held to a comment's length", %{conn: conn} do
    linkedin_commenting_connection_fixture()

    earlier =
      thought_fixture(%{
        echoes: [
          %{
            platform: "linkedin",
            state: :published,
            platform_id: "urn:li:share:7000000000000000001",
            url: "https://www.linkedin.com/feed/update/urn:li:share:7000000000000000001/"
          }
        ]
      })

    {:ok, lv, _html} = live(conn, ~p"/admin/thoughts/new?follows=#{earlier.number}")

    lv |> form("#thought-form", thought: %{body: "More."}) |> render_change()
    assert has_element?(lv, "#platform-linkedin", "A comment · 5/1,250")

    lv |> form("#thought-form") |> render_submit()
    assert has_element?(lv, "#review-linkedin-comment-note", "##{earlier.number}")
    assert has_element?(lv, "#review-linkedin-root", earlier.body)
    assert has_element?(lv, "#review-linkedin-comment", "More.")
    lv |> element("#back-button") |> render_click()

    lv |> form("#thought-form", thought: %{body: String.duplicate("a", 1300)}) |> render_change()
    assert has_element?(lv, "#review-button[disabled]")
  end
end
