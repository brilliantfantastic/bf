defmodule BrilliantFantasticWeb.Plugs.PreferencesPlug do
  @moduledoc """
  Reads the visitor's remembered choices from cookies, so the first render
  already matches them:

    * `bf_theme`: `"brilliant"` or `"fantastic"`, assigned as `:theme`.
    * `bf_thoughts_view`: the fantastic theme's view of Thoughts,
      `"logbook"`, `"billboard"` or `"pinboard"`, assigned as `:thoughts_view`.

  The root layout puts them on `<html>`. The browser writes the cookies when
  the visitor chooses (see the script in `root.html.heex`), so this plug only
  reads them. Anything else in the cookie is ignored.
  """

  import Plug.Conn

  @themes ~w(brilliant fantastic)
  @thoughts_views ~w(logbook billboard pinboard)

  def init(opts), do: opts

  def call(conn, _opts) do
    conn = fetch_cookies(conn)

    conn
    |> assign(:theme, valid(conn.cookies["bf_theme"], @themes))
    |> assign(:thoughts_view, valid(conn.cookies["bf_thoughts_view"], @thoughts_views))
  end

  defp valid(value, allowed), do: if(value in allowed, do: value)
end
