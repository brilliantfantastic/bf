defmodule Mix.Tasks.Bf.DeleteDeletedMediaTest do
  # Mix task tests cannot run async: true because Mix.shell() is process-global.
  use BrilliantFantastic.DataCase, async: false
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Thoughts.Workers
  alias Mix.Tasks.Bf.DeleteDeletedMedia

  setup do
    Mix.shell(Mix.Shell.Process)
    oban = Application.get_env(:bf, Oban)

    on_exit(fn ->
      Mix.shell(Mix.Shell.IO)
      Application.put_env(:bf, Oban, oban)
    end)
  end

  defp deleted(attrs) do
    attrs
    |> thought_fixture()
    |> Ecto.Changeset.change(deleted_at: ~U[2026-12-20 09:00:00Z])
    |> Repo.update!()
  end

  test "queues deleting the files of every deleted Thought that has some" do
    deleted(%{images: [%{key: "thoughts/photos/a.jpg"}]})
    deleted(%{link_card: %{url: "https://example.com", image_key: "thoughts/cards/b.webp"}})
    deleted(%{})
    thought_fixture(%{images: [%{key: "thoughts/photos/live.jpg"}]})

    DeleteDeletedMedia.run([])

    assert_enqueued(worker: Workers.DeleteMedia, args: %{keys: ["thoughts/photos/a.jpg"]})
    assert_enqueued(worker: Workers.DeleteMedia, args: %{keys: ["thoughts/cards/b.webp"]})
    assert [_, _] = all_enqueued(worker: Workers.DeleteMedia)
    assert_received {:mix_shell, :info, ["Queued deleting the files of 2 deleted Thought(s)."]}
  end
end
