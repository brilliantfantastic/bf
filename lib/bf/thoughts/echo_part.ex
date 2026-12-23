defmodule BrilliantFantastic.Thoughts.EchoPart do
  @moduledoc """
  One post of an Echo. A Bluesky thread is one Echo with a part per post:
  `key` is the post's record key (a TID), chosen before sending so a retry
  can check whether it already went out; `uri` is its AT URI and `url`
  where people see it.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :key, :string
    field :uri, :string
    field :url, :string
  end

  def changeset(part, attrs) do
    part
    |> cast(attrs, [:key, :uri, :url])
    |> validate_required([:key])
  end
end
