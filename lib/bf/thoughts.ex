defmodule BrilliantFantastic.Thoughts do
  @moduledoc """
  Thoughts: short messages by Jamie whose copy of record lives on the site.

  Storage isn't built yet, so this serves the backfill of Jamie's Bluesky posts,
  `BrilliantFantastic.Thoughts.Backfill`, which is what Thoughts launch with.
  The pages are only routed where `config :bf, :thoughts_enabled` is true.
  """

  alias BrilliantFantastic.Thoughts.{Backfill, Thought}

  @doc "Whether the Thoughts pages are on. Off in production until storage exists."
  @spec enabled?() :: boolean()
  def enabled?, do: Application.get_env(:bf, :thoughts_enabled, false)

  @doc "All published Thoughts, newest first."
  @spec list() :: [Thought.t()]
  def list, do: Backfill.all()

  @doc "The newest `count` Thoughts."
  @spec recent(non_neg_integer()) :: [Thought.t()]
  def recent(count), do: Enum.take(list(), count)

  @doc "Finds a Thought by its number, or returns nil."
  @spec get(integer()) :: Thought.t() | nil
  def get(number), do: Enum.find(list(), &(&1.number == number))

  @doc "The whole chain of follow-ups a Thought belongs to, oldest first."
  @spec chain(Thought.t()) :: [Thought.t()]
  def chain(thought) do
    root = root(thought)
    [root | follow_ups(root)]
  end

  @doc "Every chain, newest activity first. A Thought with no follow-ups is a chain of one."
  @spec chains() :: [[Thought.t()]]
  def chains do
    list() |> Enum.map(&chain/1) |> Enum.uniq_by(&hd(&1).number)
  end

  @doc "The Thought that follows up on this one, if any."
  @spec follow_up(Thought.t()) :: Thought.t() | nil
  def follow_up(thought), do: Enum.find(list(), &(&1.follows == thought.number))

  @doc "The Thought published just after this one, if any."
  @spec newer(Thought.t()) :: Thought.t() | nil
  def newer(thought), do: list() |> Enum.reverse() |> Enum.find(&(&1.number > thought.number))

  @doc "The Thought published just before this one, if any."
  @spec older(Thought.t()) :: Thought.t() | nil
  def older(thought), do: Enum.find(list(), &(&1.number < thought.number))

  defp root(%Thought{follows: nil} = thought), do: thought

  defp root(thought) do
    case get(thought.follows) do
      nil -> thought
      parent -> root(parent)
    end
  end

  defp follow_ups(thought) do
    case follow_up(thought) do
      nil -> []
      next -> [next | follow_ups(next)]
    end
  end
end
