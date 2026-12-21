defmodule BrilliantFantastic.Thoughts.Samples do
  @moduledoc """
  Made-up Thoughts that stand in until Thoughts can be stored.

  They cover the cases the pages must handle: short and long Thoughts,
  photos, a photo with no text, a link, edits and a chain of follow-ups.
  Only routed where `:thoughts_enabled` is set, never in production.
  """

  alias BrilliantFantastic.Thoughts.Thought

  @bluesky %{platform: "Bluesky", url: "https://bsky.app"}
  @instagram %{platform: "Instagram", url: "https://instagram.com"}

  @doc "All sample Thoughts, newest first."
  @spec all() :: [Thought.t()]
  def all do
    [
      %Thought{
        number: 48,
        published_at: ~N[2026-12-18 09:12:00],
        body:
          "Naming things is still the hardest part. I have renamed this four times since breakfast.",
        echoes: [@bluesky, @instagram]
      },
      %Thought{
        number: 47,
        published_at: ~N[2026-12-17 16:40:00],
        follows: 45,
        body:
          "Final answer: the cache was fine. The clock on the server was four minutes fast. Four minutes!",
        echoes: [@bluesky]
      },
      %Thought{
        number: 46,
        published_at: ~N[2026-12-16 12:05:00],
        body: "Here for the snacks.",
        images: [photo("brilliant", "here-for-the-snacks")],
        echoes: [@bluesky, @instagram]
      },
      %Thought{
        number: 45,
        published_at: ~N[2026-12-15 11:20:00],
        follows: 43,
        body:
          "Update on the bug: turning the cache off fixed it, which proves nothing and annoys me more.",
        echoes: [@bluesky]
      },
      %Thought{
        number: 44,
        published_at: ~N[2026-12-14 20:31:00],
        edited_at: ~N[2026-12-15 08:02:00],
        body: """
        I keep coming back to how much of a project is decided in the first week, before anybody writes anything worth keeping.

        Not the architecture. The habits. Whether people say "I don't know" out loud. Whether the first demo is a real thing on a real phone or a slide about a thing. Whether the person paying for it hears bad news on Tuesday or finds it on Friday.

        You can change a database later. It's a pain, but you can do it. I have never once seen a team change how it handles bad news halfway through.

        So now the first week is mostly that. Show something small, say something uncomfortable, and see what happens. If both go fine, the rest is just typing.

        This is the kind of thing that used to become half a blog post and then sit in a drafts folder for a year. It's better here, unfinished, than perfect over there.
        """,
        echoes: [@bluesky, @instagram]
      },
      %Thought{
        number: 43,
        published_at: ~N[2026-12-14 10:03:00],
        body:
          "There is a bug that only happens on Mondays. I would like to speak to whoever is responsible for Mondays.",
        echoes: [@bluesky, @instagram]
      },
      %Thought{
        number: 42,
        published_at: ~N[2026-12-11 14:48:00],
        body:
          "LiveView streams finally clicked for me after reading the docs slowly instead of quickly. https://hexdocs.pm/phoenix_live_view/Phoenix.LiveView.html",
        echoes: [@bluesky]
      },
      %Thought{
        number: 41,
        published_at: ~N[2026-12-09 18:22:00],
        body: "Photo day. Nobody told the keyboard.",
        images: [
          photo("fantastic", "keyboard-dude"),
          photo("fantastic", "keyboard-face"),
          photo("fantastic", "keyboard-king")
        ],
        echoes: [@bluesky, @instagram]
      },
      %Thought{number: 40, published_at: ~N[2026-12-08 17:59:00], body: "Ship it."},
      %Thought{
        number: 39,
        published_at: ~N[2026-12-06 13:10:00],
        images: [photo("brilliant", "blue-david")],
        echoes: [@instagram]
      },
      %Thought{
        number: 38,
        published_at: ~N[2026-12-04 08:45:00],
        edited_at: ~N[2026-12-04 08:51:00],
        body:
          "Every estimate I have ever given was correct for a version of the project that nobody ended up wanting. That isn't a complaint. The version they wanted was better.",
        echoes: [@bluesky, @instagram]
      }
    ]
  end

  defp photo(side, name),
    do: %{src: "/images/photos/#{side}/#{name}-960.webp", alt: "Jamie, from the #{name} shoot"}
end
