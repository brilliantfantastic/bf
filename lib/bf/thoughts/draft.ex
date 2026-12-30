defmodule BrilliantFantastic.Thoughts.Draft do
  @moduledoc """
  A Thought being written, saved as it's written so it can be finished
  later. Unlike a Thought it changes, and it has no number: publishing it
  makes the Thought and deletes the draft (see
  `BrilliantFantastic.Thoughts.publish/3`).

  It keeps what the composer had: the text, the photos already stored,
  the link card, the platforms switched on, and the Thought it follows up
  on, if any.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias BrilliantFantastic.Thoughts.{Image, LinkCard, Thought}

  @type t :: %__MODULE__{}

  schema "drafts" do
    field :body, :string, default: ""
    field :platforms, {:array, :string}, default: []

    belongs_to :follows, Thought

    embeds_many :images, Image, on_replace: :delete
    embeds_one :link_card, LinkCard, on_replace: :delete

    timestamps(type: :utc_datetime)
  end

  @doc "A draft's fields. `follows_id` is set by the composer, not cast."
  def changeset(draft, attrs) do
    draft
    |> cast(attrs, [:body, :platforms], empty_values: [nil])
    |> cast_embed(:images)
    |> cast_embed(:link_card)
  end
end
