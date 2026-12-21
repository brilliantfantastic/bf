defmodule BrilliantFantastic.MediaTest do
  use ExUnit.Case, async: false

  alias BrilliantFantastic.Media

  test "url/1 joins a media key to the configured media address" do
    assert Media.url("thoughts/62-1.webp") == "https://media.bf.lol/thoughts/62-1.webp"

    previous = Application.get_env(:bf, :media_url)
    Application.put_env(:bf, :media_url, "https://cdn.example")
    on_exit(fn -> Application.put_env(:bf, :media_url, previous) end)

    assert Media.url("thoughts/62-1.webp") == "https://cdn.example/thoughts/62-1.webp"
  end

  test "url/1 gives nil for no key" do
    assert Media.url(nil) == nil
  end
end
