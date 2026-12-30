defmodule Mix.Tasks.Bf.DeleteDeletedMedia do
  @shortdoc "Queues deleting the files of Thoughts deleted before their files were"

  @moduledoc """
  Queues a `BrilliantFantastic.Thoughts.Workers.DeleteMedia` job for every
  deleted Thought that has files on Tigris.

  Deleting a Thought now deletes its files too. This is for the Thoughts
  deleted before that, and is run once after the deploy that added it.
  Keys a live Thought or a draft still uses are skipped, so running it
  again is safe.

  ## Usage

      mix bf.delete_deleted_media

  It only queues the jobs; the site's own `media` queue runs them.
  """

  use Mix.Task

  alias BrilliantFantastic.Thoughts

  @impl Mix.Task
  def run(_args) do
    # Starts the app without running jobs or plugins here: the task exits
    # once the jobs are queued, and the site runs them.
    Mix.Task.run("app.config")
    oban = Application.get_env(:bf, Oban, [])
    Application.put_env(:bf, Oban, Keyword.merge(oban, queues: false, plugins: false))
    Mix.Task.run("app.start")

    count = Thoughts.delete_deleted_media()
    Mix.shell().info("Queued deleting the files of #{count} deleted Thought(s).")
  end
end
