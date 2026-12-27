defmodule BrilliantFantastic.Repo.Migrations.AddEchoStates do
  use Ecto.Migration

  import Ecto.Query

  @states ~w(pending sending published failed uncertain removed deleting deleted delete_failed)

  def change do
    # Every Echo stored so far is already on its platform, so the column is
    # added as `published` to backfill them, then new Echoes start `pending`.
    alter table(:echoes) do
      add :state, :string, null: false, default: "published"
      add :parts, :map, null: false, default: fragment("'[]'::jsonb")
      add :response, :map
      add :last_error, :text
      add :attempts, :integer, null: false, default: 0
      # A pending Echo has no URL until it's sent.
      modify :url, :text, null: true, from: {:text, null: false}
    end

    alter table(:echoes) do
      modify :state, :string,
        null: false,
        default: "pending",
        from: {:string, null: false, default: "published"}
    end

    create constraint(:echoes, :state_is_known,
             check: "state IN (#{Enum.map_join(@states, ", ", &"'#{&1}'")})"
           )

    execute(&backfill_bluesky_parts/0, fn -> :ok end)
  end

  # Each stored Bluesky Echo is a single post: give it one part, keyed by
  # the record key at the end of its AT URI. Rolling back drops `parts`, so
  # there's nothing to undo.
  defp backfill_bluesky_parts do
    from(e in "echoes",
      where: like(e.platform_id, "at://%"),
      select: {e.id, e.platform_id, e.url}
    )
    |> repo().all()
    |> Enum.each(fn {id, uri, url} ->
      part = %{key: uri |> String.split("/") |> List.last(), uri: uri, url: url}

      from(e in "echoes", where: e.id == ^id)
      |> repo().update_all(set: [parts: [part]])
    end)
  end
end
