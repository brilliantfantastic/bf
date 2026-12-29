defmodule BrilliantFantastic.Thoughts.Publishers.Log do
  @moduledoc """
  A publisher for development: logs the posts an Echo would make instead of
  sending them, and points the Echo at the Thought's own page. Deleting
  one only logs it too.
  """
  @behaviour BrilliantFantastic.Thoughts.Publisher

  require Logger

  alias BrilliantFantastic.Thoughts.{Echo, Text}

  @impl true
  def publish(%Echo{platform: platform, thought: thought}) do
    # Photos win over a link card, as on the platforms.
    photos = thought.images || []
    card_url = if photos == [] and thought.link_card, do: thought.link_card.url
    posts = posts(platform, thought.body, card_url)

    Logger.info(fn ->
      numbered =
        posts
        |> Enum.with_index(1)
        |> Enum.map_join("\n\n", fn {post, n} -> "[#{n}/#{length(posts)}] #{post}" end)

      card = if card_url, do: "\n\n[card] #{card_url}", else: ""
      photos = Enum.map_join(photos, "", &"\n\n[photo] #{&1.key}: #{&1.alt}")
      "Would echo Thought #{thought.number} to #{platform}:\n\n#{numbered}#{card}#{photos}"
    end)

    url = BrilliantFantasticWeb.Endpoint.url() <> "/thoughts/#{thought.number}"
    {:ok, %{url: url, platform_id: nil, response: %{"logged" => true}}}
  end

  @impl true
  def delete(%Echo{platform: platform} = echo) do
    Logger.info("Would delete Echo #{echo.id} from #{platform}")
    :ok
  end

  defp posts("bluesky", body, card_url), do: Text.Bluesky.thread(body, card_url)
  defp posts("linkedin", body, card_url), do: [Text.LinkedIn.post(body, card_url)]
end
