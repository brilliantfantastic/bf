defmodule BrilliantFantastic.Repo.Migrations.AddDeletedAtToThoughts do
  use Ecto.Migration

  def change do
    # A deleted Thought keeps its row, so its number is never reused.
    alter table(:thoughts) do
      add :deleted_at, :utc_datetime
    end
  end
end
