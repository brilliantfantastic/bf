defmodule BrilliantFantastic.Thoughts.LinkPreview.CardImage do
  @moduledoc """
  Stores a link card's image in the media bucket, so the card doesn't
  change or break when the linked site does.

  The image is resized to at most 1200 pixels wide, saved as WebP, and
  stored under a key made from its contents, so storing the same image
  twice stores it once. Downloading it is `BrilliantFantastic.Thoughts.LinkPreview`'s job.

  A Bluesky import stores a quoted post's avatar and image the same way,
  each in a folder of its own (see `BrilliantFantastic.Thoughts.Import.Bluesky`).
  """

  alias BrilliantFantastic.Media
  alias BrilliantFantastic.Media.Bucket

  @width 1200

  @doc """
  Stores an image's bytes and returns its media key,
  `thoughts/<folder>/<digest>.webp`. The folder is `cards` unless given.
  """
  @spec store(binary(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def store(bytes, folder \\ "cards") do
    with {:ok, bucket} <- Media.bucket_options(),
         {:ok, image} <- Image.from_binary(bytes),
         {:ok, image} <- Image.thumbnail(image, @width, resize: :down),
         {:ok, webp} <- Image.write(image, :memory, suffix: ".webp", quality: 80),
         key = "thoughts/#{folder}/#{digest(webp)}.webp",
         :ok <- Bucket.put(key, webp, "image/webp", bucket) do
      {:ok, key}
    end
  end

  defp digest(bytes),
    do: :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower) |> binary_part(0, 32)
end
