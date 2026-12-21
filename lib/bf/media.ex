defmodule BrilliantFantastic.Media do
  @moduledoc """
  Where Thoughts' photos and videos are served from.

  Media is stored by key, such as `thoughts/62-1.webp`, and `url/1` joins
  the key to `config :bf, :media_url`. Locally that's `/media`, served from
  `priv/static/media/`. Pointed at the media bucket's domain, every page
  serves media from Tigris instead, with no other change.
  """

  @doc "The public address of a media key, or nil for no key."
  @spec url(String.t() | nil) :: String.t() | nil
  def url(nil), do: nil
  def url(key), do: base_url() <> "/" <> key

  defp base_url, do: Application.get_env(:bf, :media_url, "/media")
end
