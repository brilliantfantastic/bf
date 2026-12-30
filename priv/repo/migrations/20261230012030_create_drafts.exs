defmodule BrilliantFantastic.Repo.Migrations.CreateDrafts do
  use Ecto.Migration

  def change do
    # A Thought being written. Unlike a Thought it changes as it's written,
    # and has no number until it's published, when it's deleted.
    create table(:drafts) do
      add :body, :text, null: false, default: ""
      add :images, :map, null: false, default: fragment("'[]'::jsonb")
      add :link_card, :map
      add :platforms, {:array, :string}, null: false, default: []
      add :follows_id, references(:thoughts, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create index(:drafts, [:follows_id])
  end
end
