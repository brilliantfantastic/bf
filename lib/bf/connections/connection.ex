defmodule BrilliantFantastic.Connections.Connection do
  @moduledoc """
  The site's sign-in to one platform, used to send Echoes there. There is
  at most one per platform.

  `display_name` and `avatar_url` are the account's name and picture on
  the platform, as of connecting, for the composer's previews.

  `credentials` holds the tokens, encrypted. `expires_at` is when an admin
  has to reconnect; only LinkedIn's tokens expire that way, since the Bluesky
  session can always be renewed with the app password.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias BrilliantFantastic.Connections.Encrypted

  @type t :: %__MODULE__{}

  schema "connections" do
    field :platform, Ecto.Enum, values: [:bluesky, :linkedin]
    field :account_id, :string
    field :account_name, :string
    field :display_name, :string
    field :avatar_url, :string
    field :credentials, Encrypted, redact: true
    field :expires_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(connection, attrs) do
    connection
    |> cast(attrs, [
      :account_id,
      :account_name,
      :display_name,
      :avatar_url,
      :credentials,
      :expires_at
    ])
    |> validate_required([:platform, :account_id, :credentials])
    |> unique_constraint(:platform)
  end
end
