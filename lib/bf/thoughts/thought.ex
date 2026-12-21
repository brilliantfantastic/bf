defmodule BrilliantFantastic.Thoughts.Thought do
  @moduledoc """
  A short message by Jamie whose copy of record lives on the site.

  `number` is its permanent address, `/thoughts/<number>`. `follows` is the
  number of the Thought this one follows up on, if any. `link_card` is the
  preview of a link in it, made from the linked page's Open Graph tags.
  `echoes` are links to its copies on other platforms.
  """

  @enforce_keys [:number, :published_at]
  defstruct [
    :number,
    :published_at,
    :edited_at,
    :follows,
    :link_card,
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
  @type echo :: %{platform: String.t(), url: String.t()}

  @type t :: %__MODULE__{
          number: pos_integer(),
          published_at: NaiveDateTime.t(),
          edited_at: NaiveDateTime.t() | nil,
          follows: pos_integer() | nil,
          body: String.t(),
          images: [image()],
          link_card: link_card() | nil,
          echoes: [echo()]
        }
end
