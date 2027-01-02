defmodule BrilliantFantastic.ThoughtsFixtures do
  @moduledoc "Thoughts for tests."

  alias BrilliantFantastic.Repo
  alias BrilliantFantastic.Thoughts.{Echo, Thought}

  @doc """
  Inserts a Thought. `:follows` is the Thought it follows up on, and
  `:echoes` a list of Echo attributes. Everything else is Thought attributes.
  """
  def thought_fixture(attrs \\ %{}) do
    {follows, attrs} = Map.pop(attrs, :follows)
    {echoes, attrs} = Map.pop(attrs, :echoes, [])
    # Increasing, so a later Thought is newer, and clear of the numbers
    # stream_fixture/0 gives its Thoughts.
    number =
      Map.get_lazy(attrs, :number, fn ->
        1_000 + System.unique_integer([:positive, :monotonic])
      end)

    attrs =
      Map.merge(
        %{
          number: number,
          published_at: DateTime.add(~U[2026-12-01 09:00:00Z], number, :hour),
          body: "Thought #{number}"
        },
        attrs
      )

    thought =
      %Thought{follows_id: follows && follows.id}
      |> Thought.changeset(attrs)
      |> Repo.insert!()

    for echo <- echoes,
        do: %Echo{thought_id: thought.id} |> Echo.changeset(echo) |> Repo.insert!()

    thought
  end

  @doc """
  A small stream covering what the pages handle: a chain of three
  follow-ups, a photo, a video, link previews to another site and to bf.lol,
  and a quote post. Every Thought has a Bluesky Echo.
  """
  def stream_fixture do
    monday =
      thought_fixture(%{
        number: 1,
        body: "There is a bug that only happens on Mondays.",
        echoes: [echo(1)]
      })

    update =
      thought_fixture(%{
        number: 2,
        follows: monday,
        body: "Turning the cache off fixed it.",
        echoes: [echo(2)]
      })

    answer =
      thought_fixture(%{
        number: 3,
        follows: update,
        body: "The server clock was fast.",
        echoes: [echo(3)]
      })

    photo =
      thought_fixture(%{
        number: 4,
        body: "Here for the snacks.",
        images: [%{key: "thoughts/test-photo.webp", alt: "A bowl of snacks"}],
        echoes: [echo(4)]
      })

    video =
      thought_fixture(%{
        number: 5,
        body: "Moving pictures.",
        video: %{
          key: "thoughts/test.mp4",
          poster_key: "thoughts/test-poster.webp",
          alt: "A short demo"
        },
        echoes: [echo(5)]
      })

    outside_link =
      thought_fixture(%{
        number: 6,
        body: "Looks dope.\n\nhttps://www.youtube.com/watch?v=test",
        link_card: %{
          url: "https://www.youtube.com/watch?v=test",
          title: "A teaser",
          description: "YouTube video",
          image_key: "thoughts/test-card.webp"
        },
        echoes: [echo(6)]
      })

    own_link =
      thought_fixture(%{
        number: 7,
        body: "A new post.\n\nhttps://bf.lol/blog/careless-spotify",
        link_card: %{url: "https://bf.lol/blog/careless-spotify", title: "Careless Spotify"},
        echoes: [echo(7)]
      })

    quote_post =
      thought_fixture(%{
        number: 8,
        body: "Good thing I never use this.",
        quote: %{
          url: "https://bsky.app/profile/news.example/post/test",
          name: "News",
          handle: "news.example",
          published_at: ~U[2026-12-01 08:00:00Z],
          text: "A breach was reported. https://news.example/story",
          avatar_key: "thoughts/avatars/news.example.webp",
          image_key: "thoughts/test-quote.webp",
          image_alt: "A phone"
        },
        echoes: [echo(8)]
      })

    %{
      chain: [monday, update, answer],
      photo: photo,
      video: video,
      outside_link: outside_link,
      own_link: own_link,
      quote_post: quote_post
    }
  end

  defp echo(n) do
    %{
      platform: "bluesky",
      state: :published,
      url: "https://bsky.app/profile/bf.lol/post/test#{n}",
      platform_id: "at://did:plc:test/app.bsky.feed.post/test#{n}"
    }
  end
end
