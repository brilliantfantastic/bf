defmodule BrilliantFantastic.Thoughts.Thought do
  @moduledoc """
  A short message by Jamie whose copy of record lives on the site.

  `number` is its permanent address, `/thoughts/<number>`. `follows` is the
  Thought this one follows up on, if any. Its photos, video, link preview
  and quoted post are stored with it; media is referred to by key (see
  `BrilliantFantastic.Media`). `echoes` are its copies on other platforms.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias BrilliantFantastic.Thoughts.{Echo, Image, LinkCard, QuoteThought, Video}

  @type t :: %__MODULE__{}

  schema "thoughts" do
    field :number, :integer
    field :body, :string, default: ""
    field :published_at, :utc_datetime
    field :edited_at, :utc_datetime

    belongs_to :follows, __MODULE__
    has_many :echoes, Echo, on_replace: :delete

    embeds_many :images, Image, on_replace: :delete
    embeds_one :video, Video, on_replace: :delete
    embeds_one :link_card, LinkCard, on_replace: :delete
    embeds_one :quote, QuoteThought, on_replace: :delete

    timestamps(type: :utc_datetime)
  end

  @doc """
  A Thought's own fields and media. `follows_id` is set by whoever links
  the follow-up, not cast.
  """
  def changeset(thought, attrs) do
    thought
    |> cast(attrs, [:number, :body, :published_at, :edited_at], empty_values: [nil])
    |> validate_required([:number, :published_at])
    |> validate_number(:number, greater_than: 0)
    |> cast_embed(:images)
    |> cast_embed(:video)
    |> cast_embed(:link_card)
    |> cast_embed(:quote)
    |> unique_constraint(:number)
  end

  @doc "A Thought from the Bluesky backfill, with the Echoes it already has."
  def backfill_changeset(thought, attrs) do
    thought
    |> changeset(attrs)
    |> cast_assoc(:echoes, with: &Echo.changeset/2)
  end
end
