defmodule BrilliantFantastic.Thoughts.LinkCard do
  @moduledoc """
  The preview of a link in a Thought, as the linked page's Open Graph tags
  gave it when the Thought was published. `image_key` is a media key.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :url, :string
    field :title, :string, default: ""
    field :description, :string, default: ""
    field :image_key, :string
  end

  def changeset(card, attrs) do
    card
    |> cast(attrs, [:url, :title, :description, :image_key], empty_values: [nil])
    |> validate_required([:url])
  end
end
