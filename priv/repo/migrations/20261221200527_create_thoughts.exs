defmodule BrilliantFantastic.Repo.Migrations.CreateThoughts do
  use Ecto.Migration

  def change do
    # A Thought's photos, video, link preview and quoted post belong to it
    # alone, so they are stored with it as JSON.
    create table(:thoughts) do
      add :number, :integer, null: false
      add :body, :text, null: false, default: ""
      add :published_at, :utc_datetime, null: false
      add :edited_at, :utc_datetime
      add :follows_id, references(:thoughts, on_delete: :nilify_all)
      add :images, :map, null: false, default: fragment("'[]'::jsonb")
      add :video, :map
      add :link_card, :map
      add :quote, :map

      timestamps(type: :utc_datetime)
    end

    create unique_index(:thoughts, [:number])
    create index(:thoughts, [:follows_id])

    create table(:echoes) do
      add :thought_id, references(:thoughts, on_delete: :delete_all), null: false
      add :platform, :string, null: false
      add :url, :text, null: false
      add :platform_id, :text

      timestamps(type: :utc_datetime)
    end

    create unique_index(:echoes, [:thought_id, :platform])
  end
end
