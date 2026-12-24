defmodule BrilliantFantastic.Repo.Migrations.CreateConnections do
  use Ecto.Migration

  def change do
    create table(:connections) do
      add :platform, :string, null: false
      # Who the connection signs in as: the Bluesky DID and handle, or the
      # LinkedIn member URN and name.
      add :account_id, :string, null: false
      add :account_name, :string
      # Tokens, encrypted with a key derived from secret_key_base.
      add :credentials, :text, null: false
      # When Jamie has to reconnect. Only LinkedIn's tokens expire this way.
      add :expires_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:connections, [:platform])
  end
end
