defmodule BrilliantFantastic.Thoughts.Video do
  @moduledoc """
  A video in a Thought that came from Bluesky: the video's media key, the poster shown
  before it plays, and alt text. Thoughts written on the site have none.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :key, :string
    field :poster_key, :string
    field :alt, :string, default: ""
  end

  def changeset(video, attrs) do
    video
    |> cast(attrs, [:key, :poster_key, :alt], empty_values: [nil])
    |> validate_required([:key])
  end
end
