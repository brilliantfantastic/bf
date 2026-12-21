defmodule Mix.Tasks.Bf.Media.Upload do
  @shortdoc "Uploads Thoughts' media to the media bucket"

  @moduledoc """
  Uploads every file under `priv/static/media` to the media bucket on Tigris,
  at the same key it's served at locally (`thoughts/62-1.webp` and so on).
  Files already in the bucket are skipped.

      TIGRIS_ACCESS_KEY_ID=... TIGRIS_SECRET_ACCESS_KEY=... mix bf.media.upload

  The access key comes from the environment and is never stored. The bucket
  and endpoint come from `config :bf, :media_bucket` and `:media_endpoint`.

  Once the files are up, point `config :bf, :media_url` at the bucket's
  domain, and the files can leave `priv/static/media`.

  ## Options

    * `--source` - the folder to upload (default `priv/static/media`)
    * `--bucket` - overrides the configured bucket
    * `--force` - uploads files even if they're already in the bucket
    * `--dry-run` - lists what would be uploaded without uploading
  """
  use Mix.Task

  alias BrilliantFantastic.Media.Bucket

  @switches [source: :string, bucket: :string, force: :boolean, dry_run: :boolean]

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: @switches)
    Application.ensure_all_started(:req)

    source = Keyword.get(opts, :source, "priv/static/media")
    files = source |> Path.join("**/*") |> Path.wildcard() |> Enum.filter(&File.regular?/1)
    bucket_opts = bucket_opts(opts)

    Mix.shell().info("#{length(files)} files in #{source} -> #{bucket_opts[:bucket]}")

    results = Enum.map(files, &upload(&1, Path.relative_to(&1, source), bucket_opts, opts))
    counts = Enum.frequencies(results)

    Mix.shell().info(
      "Uploaded #{counts[:uploaded] || 0}, skipped #{counts[:skipped] || 0}, failed #{counts[:failed] || 0}"
    )

    if counts[:failed], do: Mix.raise("Some files failed to upload")
  end

  defp upload(file, key, bucket_opts, opts) do
    cond do
      opts[:dry_run] ->
        Mix.shell().info("would upload #{key}")
        :uploaded

      !opts[:force] && Bucket.exists?(key, bucket_opts) == {:ok, true} ->
        Mix.shell().info("skipped #{key} (already there)")
        :skipped

      true ->
        case Bucket.put(key, File.read!(file), MIME.from_path(file), bucket_opts) do
          :ok ->
            Mix.shell().info("uploaded #{key}")
            :uploaded

          {:error, reason} ->
            Mix.shell().error("failed #{key}: #{inspect(reason)}")
            :failed
        end
    end
  end

  defp bucket_opts(opts) do
    [
      bucket: opts[:bucket] || Application.fetch_env!(:bf, :media_bucket),
      endpoint: Application.fetch_env!(:bf, :media_endpoint),
      access_key_id: env!("TIGRIS_ACCESS_KEY_ID", opts),
      secret_access_key: env!("TIGRIS_SECRET_ACCESS_KEY", opts)
    ]
  end

  defp env!(name, opts) do
    value = System.get_env(name)

    cond do
      is_binary(value) and value != "" -> value
      opts[:dry_run] -> "dry-run"
      true -> Mix.raise("Set #{name} to the media bucket's access key")
    end
  end
end
