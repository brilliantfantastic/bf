defmodule BrilliantFantastic.Thoughts.Image do
  @moduledoc """
  A photo in a Thought: its media key, alt text, and size in pixels.
  Photos from the Bluesky backfill have no size.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :key, :string
    field :alt, :string, default: ""
    field :width, :integer
    field :height, :integer
  end

  def changeset(image, attrs) do
    image
    |> cast(attrs, [:key, :alt, :width, :height], empty_values: [nil])
    |> validate_required([:key])
  end
end
