defmodule BrilliantFantastic.Thoughts.Thought do
  @moduledoc """
  A short message by Jamie whose copy of record lives on the site.

  `number` is its permanent address, `/thoughts/<number>`. `follows` is the
  number of the Thought this one follows up on, if any. `link_card` is the
  preview of a link in it, made from the linked page's Open Graph tags.
  `video` is a video that came with a backfilled Bluesky post; Thoughts
  written on the site don't have one. `quote` is the Bluesky post a
  backfilled quote post quotes. `echoes` are links to its copies on other
  platforms.
  """

  @enforce_keys [:number, :published_at]
  defstruct [
    :number,
    :published_at,
    :edited_at,
    :follows,
    :link_card,
    :video,
    :quote,
    body: "",
    images: [],
    echoes: []
  ]

  @type image :: %{src: String.t(), alt: String.t()}
  @type link_card :: %{
          optional(:image) => String.t(),
          url: String.t(),
          title: String.t(),
          description: String.t()
        }
  @type video :: %{src: String.t(), poster: String.t(), alt: String.t()}
  @type quote :: %{
          optional(:avatar) => String.t(),
          optional(:image) => String.t(),
          optional(:image_alt) => String.t(),
          optional(:video) => boolean(),
          url: String.t(),
          name: String.t(),
          handle: String.t(),
          published_at: NaiveDateTime.t(),
          text: String.t()
        }
  @type echo :: %{platform: String.t(), url: String.t()}

  @type t :: %__MODULE__{
          number: pos_integer(),
          published_at: NaiveDateTime.t(),
          edited_at: NaiveDateTime.t() | nil,
          follows: pos_integer() | nil,
          body: String.t(),
          images: [image()],
          link_card: link_card() | nil,
          video: video() | nil,
          quote: quote() | nil,
          echoes: [echo()]
        }
end
