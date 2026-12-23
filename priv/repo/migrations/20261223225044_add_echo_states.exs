defmodule BrilliantFantastic.Repo.Migrations.AddEchoStates do
  use Ecto.Migration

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

    execute "ALTER TABLE echoes ALTER COLUMN state SET DEFAULT 'pending'",
            "ALTER TABLE echoes ALTER COLUMN state SET DEFAULT 'published'"

    create constraint(:echoes, :state_is_known,
             check: "state IN (#{Enum.map_join(@states, ", ", &"'#{&1}'")})"
           )

    # Each stored Bluesky Echo is a single post: give it one part, keyed by
    # the record key at the end of its AT URI.
    execute """
            UPDATE echoes
            SET parts = jsonb_build_array(jsonb_build_object(
              'key', regexp_replace(platform_id, '^.*/', ''),
              'uri', platform_id,
              'url', url
            ))
            WHERE platform_id LIKE 'at://%'
            """,
            ""
  end
end
