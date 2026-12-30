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

  @doc """
  Marks an `uncertain` Echo `published` from the address of the post an
  admin found on the platform. The address must be on the platform's own
  site. A LinkedIn address that names its post's URN also sets
  `platform_id`, which deleting the post later needs. For a follow-up's
  comment, only the comment's own URN does: its address names the post
  it's on too, which mustn't be deleted in its place.
  """
  def posted_changeset(echo, attrs) do
    echo
    |> cast(attrs, [:url])
    |> update_change(:url, &String.trim/1)
    |> validate_required([:url], message: "paste the post's address")
    |> validate_change(:url, fn :url, url ->
      if on_platform?(url, echo.platform),
        do: [],
        else: [url: "isn't a #{platform_site(echo.platform)} address"]
    end)
    |> put_platform_id()
    |> put_change(:state, :published)
    |> put_change(:last_error, nil)
  end

  @post_urn ~r/urn:li:(?:share|ugcPost):\d+/
  @comment_urn ~r/urn:li:comment:\(urn:li:\w+:\d+,\d+\)/

  @platform_sites %{"bluesky" => "bsky.app", "linkedin" => "linkedin.com"}

  defp platform_site(platform), do: Map.get(@platform_sites, platform, platform)

  defp on_platform?(url, platform) do
    site = platform_site(platform)

    case URI.parse(url) do
      %URI{scheme: "https", host: host} when is_binary(host) ->
        host == site or String.ends_with?(host, "." <> site)

      _other ->
        false
    end
  end

  defp put_platform_id(%{valid?: true} = changeset) do
    url = URI.decode(get_change(changeset, :url))
    pattern = if comment?(changeset.data), do: @comment_urn, else: @post_urn

    case Regex.run(pattern, url) do
      [urn] -> put_change(changeset, :platform_id, urn)
      nil -> changeset
    end
  end

  defp put_platform_id(changeset), do: changeset

  # A LinkedIn comment's saved body names the post it's on.
  defp comment?(%__MODULE__{parts: [%{record: record} | _]}) when is_map(record),
    do: is_map_key(record, "object") or is_map_key(record, :object)

  defp comment?(_echo), do: false

  defp validate_url_when_published(changeset) do
    if get_field(changeset, :state) == :published,
      do: validate_required(changeset, [:url]),
      else: changeset
  end
end
