defmodule BrilliantFantastic.Thoughts.Thought do
  @moduledoc """
  A short message by Jamie whose copy of record lives on the site.

  `number` is its permanent address, `/thoughts/<number>`. `follows` is the
  number of the Thought this one follows up on, if any. `echoes` are links to
  its copies on other platforms.
  """

  @enforce_keys [:number, :published_at]
  defstruct [
    :number,
    :published_at,
    :edited_at,
    :follows,
    body: "",
    images: [],
    echoes: []
  ]

  @type image :: %{src: String.t(), alt: String.t()}
  @type echo :: %{platform: String.t(), url: String.t()}

  @type t :: %__MODULE__{
          number: pos_integer(),
          published_at: NaiveDateTime.t(),
          edited_at: NaiveDateTime.t() | nil,
          follows: pos_integer() | nil,
          body: String.t(),
          images: [image()],
          echoes: [echo()]
        }
end
