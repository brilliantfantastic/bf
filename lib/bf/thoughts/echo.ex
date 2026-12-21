defmodule BrilliantFantastic.Thoughts.Echo do
  @moduledoc """
  A Thought's copy on another platform. `url` is where people see it;
  `platform_id` is the platform's own id for it, such as a Bluesky AT URI,
  which deleting it will need.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias BrilliantFantastic.Thoughts.Thought

  schema "echoes" do
    field :platform, :string
    field :url, :string
    field :platform_id, :string

    belongs_to :thought, Thought

    timestamps(type: :utc_datetime)
  end

  def changeset(echo, attrs) do
    echo
    |> cast(attrs, [:platform, :url, :platform_id])
    |> validate_required([:platform, :url])
    |> unique_constraint([:thought_id, :platform])
  end
end
