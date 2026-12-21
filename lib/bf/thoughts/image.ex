defmodule BrilliantFantastic.Thoughts.Image do
  @moduledoc "A photo in a Thought: its media key and alt text."
  use Ecto.Schema

  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :key, :string
    field :alt, :string, default: ""
  end

  def changeset(image, attrs) do
    image
    |> cast(attrs, [:key, :alt], empty_values: [nil])
    |> validate_required([:key])
  end
end
