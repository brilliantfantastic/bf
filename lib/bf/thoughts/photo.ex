defmodule BrilliantFantastic.Thoughts.Photo do
  @moduledoc """
  Turns a photo an admin uploads into the one the site and the platforms
  show, and keeps the original.

  `process/1` turns it upright (from its EXIF orientation), fits it within
  2048 pixels on its longer side, and writes it as a JPEG with no
  metadata: no GPS position, camera details or timestamps. It is turned
  upright first because the orientation goes with the rest of the
  metadata.

  `store/1` processes a photo, then puts the untouched original in the
  private uploads bucket and the processed JPEG in the public media
  bucket (see `BrilliantFantastic.Media`). Both are keyed by one new
  UUID, so a key never changes:

    * original: `thoughts/photos/<uuid>/original.jpg`
    * public: `thoughts/photos/<uuid>.jpg`

  A file that can't be decoded is `{:error, :unreadable}`. Uploads accept
  JPEG only, so Safari converts an iPhone's HEIC, but a HEIC that gets
  through can be opened and then fails to decode: it is only known to be
  readable once the JPEG has been written.
  """

  alias BrilliantFantastic.Media
  alias BrilliantFantastic.Media.Bucket

  @max_side 2048
  @quality 85

  @type processed :: %{jpeg: binary(), width: pos_integer(), height: pos_integer()}

  @doc "Processes a photo's bytes into a stripped, upright JPEG."
  @spec process(binary()) :: {:ok, processed()} | {:error, :unreadable}
  def process(bytes) when is_binary(bytes) do
    with {:ok, image} <- Image.from_binary(bytes),
         {:ok, {image, _flags}} <- Image.autorotate(image),
         {:ok, image} <- Image.thumbnail(image, @max_side, resize: :down),
         {:ok, jpeg} <-
           Image.write(image, :memory, suffix: ".jpg", quality: @quality, strip_metadata: true) do
      {:ok, %{jpeg: jpeg, width: Image.width(image), height: Image.height(image)}}
    else
      {:error, _reason} -> {:error, :unreadable}
    end
  end

  # Smaller and smaller, until a JPEG fits a platform's limit.
  @fits [{2048, 80}, {1600, 80}, {1600, 70}, {1280, 70}, {1024, 65}]

  @doc """
  A stored photo's JPEG, made small enough for a platform that takes at
  most `max_bytes`: as it is when it fits, otherwise smaller and more
  compressed, a step at a time. The same JPEG always gives the same
  result, so a retry uploads the same bytes.
  """
  @spec fit(binary(), pos_integer()) :: {:ok, binary()} | {:error, :too_large | :unreadable}
  def fit(jpeg, max_bytes) when byte_size(jpeg) <= max_bytes, do: {:ok, jpeg}

  def fit(jpeg, max_bytes) do
    case Image.from_binary(jpeg) do
      {:ok, image} ->
        Enum.find_value(@fits, {:error, :too_large}, &fit_step(image, &1, max_bytes))

      {:error, _reason} ->
        {:error, :unreadable}
    end
  end

  defp fit_step(image, {side, quality}, max_bytes) do
    with {:ok, smaller} <- Image.thumbnail(image, side, resize: :down),
         {:ok, bytes} <-
           Image.write(smaller, :memory, suffix: ".jpg", quality: quality, strip_metadata: true),
         true <- byte_size(bytes) <= max_bytes do
      {:ok, bytes}
    else
      _too_big -> nil
    end
  end

  @doc """
  Processes a photo and stores it, returning the public JPEG's key and
  size, the attributes of a `BrilliantFantastic.Thoughts.Image` without
  its alt text.
  """
  @spec store(binary()) ::
          {:ok, %{key: String.t(), width: pos_integer(), height: pos_integer()}}
          | {:error, :unreadable | :not_configured | term()}
  def store(bytes) when is_binary(bytes) do
    id = Ecto.UUID.generate()

    with {:ok, photo} <- process(bytes),
         {:ok, uploads} <- Media.bucket_options(:uploads),
         {:ok, media} <- Media.bucket_options(:media),
         :ok <- Bucket.put("thoughts/photos/#{id}/original.jpg", bytes, "image/jpeg", uploads),
         key = "thoughts/photos/#{id}.jpg",
         :ok <- Bucket.put(key, photo.jpeg, "image/jpeg", media) do
      {:ok, %{key: key, width: photo.width, height: photo.height}}
    end
  end
end
