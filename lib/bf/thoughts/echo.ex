defmodule BrilliantFantastic.Thoughts.Echo do
  @moduledoc """
  A Thought's copy on another platform, one per Thought per platform.

  `url` is where people see it (a thread's first post); `platform_id` is the
  platform's own id for it, such as a Bluesky AT URI. `parts` are its posts,
  `response` the platform's raw reply, and `last_error` and `attempts` track
  sending it.

  ## States

    * `pending`: waiting to be sent
    * `sending`: being sent
    * `published`: on the platform
    * `failed`: gave up sending; waits for a retry
    * `uncertain`: may or may not have posted (LinkedIn only); waits for an admin
    * `removed`: gone from the platform without us deleting it
    * `deleting`: being deleted from the platform
    * `deleted`: deleted from the platform
    * `delete_failed`: couldn't be deleted; waits for removal by hand
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias BrilliantFantastic.Thoughts.{EchoPart, Thought}

  @states ~w(pending sending published failed uncertain removed deleting deleted delete_failed)a

  @type t :: %__MODULE__{}

  schema "echoes" do
    field :platform, :string
    field :state, Ecto.Enum, values: @states, default: :pending
    field :url, :string
    field :platform_id, :string
    field :response, :map
    field :last_error, :string
    field :attempts, :integer, default: 0

    embeds_many :parts, EchoPart, on_replace: :delete
    belongs_to :thought, Thought

    timestamps(type: :utc_datetime)
  end

  @doc "Every state an Echo can be in."
  def states, do: @states

  def changeset(echo, attrs) do
    echo
    |> cast(attrs, [:platform, :state, :url, :platform_id, :response, :last_error, :attempts])
    |> cast_embed(:parts)
    |> validate_required([:platform, :state])
    |> validate_url_when_published()
    |> validate_number(:attempts, greater_than_or_equal_to: 0)
    |> unique_constraint([:thought_id, :platform])
    |> check_constraint(:state, name: :state_is_known)
  end

  defp validate_url_when_published(changeset) do
    if get_field(changeset, :state) == :published,
      do: validate_required(changeset, [:url]),
      else: changeset
  end
end
