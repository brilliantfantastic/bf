defmodule BrilliantFantasticWeb.Prototype.ThoughtsData do
  @moduledoc """
  PROTOTYPE, throwaway. Made-up Thoughts for judging the design (BF-196).
  Nothing here was written by Jamie.
  """

  @bsky {"Bluesky", "https://bsky.app"}
  @insta {"Instagram", "https://instagram.com"}

  @thoughts [
    %{
      n: 48,
      at: ~N[2026-12-18 09:12:00],
      text:
        "Naming things is still the hardest part. I have renamed this four times since breakfast.",
      echoes: [@bsky, @insta]
    },
    %{
      n: 47,
      at: ~N[2026-12-17 16:40:00],
      follows: 45,
      text:
        "Final answer: the cache was fine. The clock on the server was four minutes fast. Four minutes!",
      echoes: [@bsky]
    },
    %{
      n: 46,
      at: ~N[2026-12-16 12:05:00],
      text: "Here for the snacks.",
      images: [{"/images/photos/brilliant/here-for-the-snacks-960.webp", "Sample photo"}],
      echoes: [@bsky, @insta]
    },
    %{
      n: 45,
      at: ~N[2026-12-15 11:20:00],
      follows: 43,
      text:
        "Update on the bug: turning the cache off fixed it, which proves nothing and annoys me more.",
      echoes: [@bsky]
    },
    %{
      n: 44,
      at: ~N[2026-12-14 20:31:00],
      edited: ~N[2026-12-15 08:02:00],
      text: """
      I keep coming back to how much of a project is decided in the first week, before anybody writes anything worth keeping.

      Not the architecture. The habits. Whether people say "I don't know" out loud. Whether the first demo is a real thing on a real phone or a slide about a thing. Whether the person paying for it hears bad news on Tuesday or finds it on Friday.

      You can change a database later. It's a pain, but you can do it. I have never once seen a team change how it handles bad news halfway through.

      So now the first week is mostly that. Show something small, say something uncomfortable, and see what happens. If both go fine, the rest is just typing.

      This is the kind of thing that used to become half a blog post and then sit in a drafts folder for a year. It's better here, unfinished, than perfect over there.
      """,
      echoes: [@bsky, @insta]
    },
    %{
      n: 43,
      at: ~N[2026-12-14 10:03:00],
      text:
        "There is a bug that only happens on Mondays. I would like to speak to whoever is responsible for Mondays.",
      echoes: [@bsky, @insta]
    },
    %{
      n: 42,
      at: ~N[2026-12-11 14:48:00],
      text:
        "LiveView streams finally clicked for me after reading the docs slowly instead of quickly. https://hexdocs.pm/phoenix_live_view/Phoenix.LiveView.html",
      echoes: [@bsky]
    },
    %{
      n: 41,
      at: ~N[2026-12-09 18:22:00],
      text: "Photo day. Nobody told the keyboard.",
      images: [
        {"/images/photos/fantastic/keyboard-dude-960.webp", "Sample photo"},
        {"/images/photos/fantastic/keyboard-face-960.webp", "Sample photo"},
        {"/images/photos/fantastic/keyboard-king-960.webp", "Sample photo"}
      ],
      echoes: [@bsky, @insta]
    },
    %{n: 40, at: ~N[2026-12-08 17:59:00], text: "Ship it.", echoes: []},
    %{
      n: 39,
      at: ~N[2026-12-06 13:10:00],
      text: "",
      images: [{"/images/photos/brilliant/blue-david-960.webp", "Sample photo"}],
      echoes: [@insta]
    },
    %{
      n: 38,
      at: ~N[2026-12-04 08:45:00],
      edited: ~N[2026-12-04 08:51:00],
      text:
        "Every estimate I have ever given was correct for a version of the project that nobody ended up wanting. That isn't a complaint. The version they wanted was better.",
      echoes: [@bsky, @insta]
    }
  ]

  @defaults %{text: "", images: [], echoes: [], edited: nil, follows: nil}

  def all, do: Enum.map(@thoughts, &Map.merge(@defaults, &1))
  def get(n), do: Enum.find(all(), &(&1.n == n))

  @doc "The whole chain a Thought belongs to, oldest first."
  def chain(thought) do
    root = root(thought)
    [root | after_thought(root)]
  end

  @doc "Chains, ordered by their newest Thought."
  def chains do
    all() |> Enum.map(&chain/1) |> Enum.uniq_by(&hd(&1).n)
  end

  def newer(t), do: all() |> Enum.reverse() |> Enum.find(&(&1.n > t.n))
  def older(t), do: Enum.find(all(), &(&1.n < t.n))

  defp root(%{follows: nil} = t), do: t
  defp root(t), do: t.follows |> get() |> root()

  defp after_thought(t) do
    case Enum.find(all(), &(&1.follows == t.n)) do
      nil -> []
      next -> [next | after_thought(next)]
    end
  end
end
