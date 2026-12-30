defmodule BrilliantFantastic.Thoughts.Workers.DeleteMedia do
  @moduledoc """
  Deletes a deleted Thought's or a discarded draft's files from Tigris.
  Queued in the same transaction as the delete (see
  `BrilliantFantastic.Thoughts.delete_thought/1` and `discard_draft/1`).

  The job's `keys` are media keys: photos, the link card's image, and a
  backfilled video and its poster. Each goes from the public media
  bucket. A photo stored on the site, `thoughts/photos/<uuid>.jpg`, also
  has its untouched original deleted from the private uploads bucket (see
  `BrilliantFantastic.Thoughts.Photo`).

  A key can be shared: link cards are keyed by their image's contents, and
  a published draft's photos are its Thought's. So when it runs, the job
  skips any key a Thought that isn't deleted, or a draft, still uses.

  A key that's already gone is fine. Any other failure is retried, up to
  5 attempts. Without the Tigris access key it snoozes, as sending does
  without a publisher.
  """
  use Oban.Worker, queue: :media, max_attempts: 5

  alias BrilliantFantastic.{Media, Repo}
  alias BrilliantFantastic.Media.Bucket
  alias BrilliantFantastic.Thoughts.{Draft, Thought}

  @photo ~r"\Athoughts/photos/([0-9a-f-]{36})\.jpg\z"

  @doc """
  A job to delete a Thought's or a draft's files, or nil when it has none.
  """
  @spec new_for(Thought.t() | Draft.t()) :: Oban.Job.changeset() | nil
  def new_for(thought_or_draft) do
    case keys(thought_or_draft) do
      [] -> nil
      keys -> new(%{keys: keys})
    end
  end

  @doc """
  The media keys of a Thought's files, or of a draft's photos.
  """
  @spec keys(Thought.t() | Draft.t()) :: [String.t()]
  def keys(%Thought{} = thought) do
    compact(photo_keys(thought) ++ [card_key(thought.link_card)] ++ video_keys(thought.video))
  end

  def keys(%Draft{} = draft), do: compact(photo_keys(draft))

  defp photo_keys(thought_or_draft), do: Enum.map(thought_or_draft.images, & &1.key)

  defp card_key(nil), do: nil
  defp card_key(card), do: card.image_key

  defp video_keys(nil), do: []
  defp video_keys(video), do: [video.key, video.poster_key]

  defp compact(keys), do: keys |> Enum.reject(&is_nil/1) |> Enum.uniq()

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"keys" => keys}}) do
    with {:ok, media} <- Media.bucket_options(:media),
         {:ok, uploads} <- Media.bucket_options(:uploads) do
      in_use = in_use(keys)

      keys
      |> Enum.reject(&(&1 in in_use))
      |> Enum.flat_map(&with_original(&1, media, uploads))
      |> delete_all()
    else
      {:error, :not_configured} -> {:snooze, 3600}
    end
  end

  defp with_original(key, media, uploads) do
    case Regex.run(@photo, key) do
      [_key, id] -> [{key, media}, {"thoughts/photos/#{id}/original.jpg", uploads}]
      nil -> [{key, media}]
    end
  end

  # Tries every key, so one failure doesn't hold up the rest. A retry
  # tries them all again; the ones already deleted answer 404.
  defp delete_all(deletes) do
    deletes
    |> Enum.map(fn {key, opts} -> {key, Bucket.delete(key, opts)} end)
    |> Enum.reject(fn {_key, result} -> result == :ok end)
    |> case do
      [] -> :ok
      failed -> {:error, Map.new(failed, fn {key, {:error, reason}} -> {key, reason} end)}
    end
  end

  # The keys a Thought that isn't deleted, or any draft, still uses.
  defp in_use(keys) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT k FROM unnest($1::text[]) AS k
        WHERE EXISTS (
          SELECT 1 FROM thoughts AS t
          WHERE t.deleted_at IS NULL
            AND (t.images @> jsonb_build_array(jsonb_build_object('key', k))
              OR t.link_card->>'image_key' = k
              OR t.video->>'key' = k
              OR t.video->>'poster_key' = k)
        ) OR EXISTS (
          SELECT 1 FROM drafts AS d
          WHERE d.images @> jsonb_build_array(jsonb_build_object('key', k))
            OR d.link_card->>'image_key' = k
        )
        """,
        [keys]
      )

    List.flatten(rows)
  end
end
