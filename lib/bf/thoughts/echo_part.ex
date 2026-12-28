defmodule BrilliantFantastic.Thoughts.EchoPart do
  @moduledoc """
  One post of an Echo. A Bluesky thread is one Echo with a part per post:
  `key` is the post's record key (a TID), chosen before sending so a retry
  can check whether it already went out; `uri` is its AT URI and `url`
  where people see it. `record` is the post exactly as it's sent and `cid`
  its content ID, both saved before sending so a retry sends the same
  request.

  A LinkedIn Echo has one part, with no key since LinkedIn names the post
  itself: its `record` is the post as it's sent, saved just before sending.
  An attempt that finds it there knows an earlier one may have posted.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :key, :string
    field :uri, :string
    field :url, :string
    field :cid, :string
    field :record, :map
  end

  def changeset(part, attrs) do
    part
    |> cast(attrs, [:key, :uri, :url, :cid, :record])
  end
end
