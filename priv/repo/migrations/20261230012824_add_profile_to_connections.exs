defmodule BrilliantFantastic.Repo.Migrations.AddProfileToConnections do
  use Ecto.Migration

  def change do
    alter table(:connections) do
      add :display_name, :string
      add :avatar_url, :text
    end
  end
end
