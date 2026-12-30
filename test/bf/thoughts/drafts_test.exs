defmodule BrilliantFantastic.Thoughts.DraftsTest do
  use BrilliantFantastic.DataCase, async: true

  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.Draft

  test "save_draft/2 saves a new draft, then changes the same one" do
    earlier = thought_fixture()

    assert {:ok, draft} =
             Thoughts.save_draft(nil, %{
               body: "Half a thought",
               images: [%{key: "thoughts/photos/a.jpg", alt: ""}],
               link_card: %{url: "https://example.com", title: "Example"},
               platforms: ["bluesky"],
               follows_id: earlier.id
             })

    assert draft.follows_id == earlier.id
    assert [%{key: "thoughts/photos/a.jpg"}] = draft.images

    assert {:ok, saved} =
             Thoughts.save_draft(draft, %{body: "A whole thought", platforms: [], follows_id: nil})

    assert saved.id == draft.id

    assert %Draft{body: "A whole thought", platforms: [], follows_id: nil} =
             Thoughts.get_draft(draft.id)
  end

  test "list_drafts/0 has the one changed most recently first" do
    {:ok, older} = Thoughts.save_draft(nil, %{body: "Older"})
    {:ok, newer} = Thoughts.save_draft(nil, %{body: "Newer"})

    older
    |> Ecto.Changeset.change(updated_at: DateTime.add(DateTime.utc_now(:second), -60))
    |> Repo.update!()

    assert Enum.map(Thoughts.list_drafts(), & &1.id) == [newer.id, older.id]
  end

  test "discard_draft/1 deletes it, and doesn't mind one already gone" do
    {:ok, draft} = Thoughts.save_draft(nil, %{body: "Nah"})

    assert Thoughts.discard_draft(draft) == :ok
    assert Thoughts.get_draft(draft.id) == nil
    assert Thoughts.discard_draft(draft) == :ok
  end

  test "publish/3 with :draft deletes the draft with the Thought saved" do
    {:ok, draft} = Thoughts.save_draft(nil, %{body: "Ready"})

    assert {:ok, thought} = Thoughts.publish(%{body: "Ready"}, [], draft: draft)
    assert thought.number
    assert Thoughts.get_draft(draft.id) == nil
  end

  test "publish/3 keeps the draft when the Thought can't be saved" do
    {:ok, draft} = Thoughts.save_draft(nil, %{body: " "})

    assert {:error, _changeset} = Thoughts.publish(%{body: " "}, [], draft: draft)
    assert Thoughts.get_draft(draft.id)
  end
end
