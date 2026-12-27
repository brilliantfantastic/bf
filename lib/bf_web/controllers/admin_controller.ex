defmodule BrilliantFantasticWeb.AdminController do
  @moduledoc """
  `/admin` itself, which has no page of its own. Signed in, it goes to the
  admin's first page; signed out, `:require_authenticated_user` sends it to
  `/admin/login` first.
  """
  use BrilliantFantasticWeb, :controller

  alias BrilliantFantasticWeb.UserAuth

  def index(conn, _params), do: redirect(conn, to: UserAuth.signed_in_path(conn))
end
