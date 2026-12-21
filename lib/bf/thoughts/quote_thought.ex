defmodule BrilliantFantastic.Thoughts.QuoteThought do
  @moduledoc """
  The Bluesky post a quote post from Bluesky quotes, as it was when quoted:
  its author, date, text and first image or video thumbnail. Avatar and
  image are media keys. `video` says the image is a video's thumbnail.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :url, :string
    field :name, :string
    field :handle, :string
    field :published_at, :utc_datetime
    field :text, :string, default: ""
    field :avatar_key, :string
    field :image_key, :string
    field :image_alt, :string, default: ""
    field :video, :boolean, default: false
  end

  @fields [
    :url,
    :name,
    :handle,
    :published_at,
    :text,
    :avatar_key,
    :image_key,
    :image_alt,
    :video
  ]

  def changeset(quote, attrs) do
    quote
    |> cast(attrs, @fields, empty_values: [nil])
    |> validate_required([:url, :name, :handle, :published_at])
  end
end
