defmodule BrilliantFantasticWeb.UserSessionController do
  use BrilliantFantasticWeb, :controller

  alias BrilliantFantastic.Accounts
  alias BrilliantFantasticWeb.UserAuth

  def create(conn, %{"user" => %{"token" => token}}) do
    case Accounts.sign_in_by_magic_link(token) do
      {:ok, user} ->
        conn
        |> put_flash(:info, "Signed in.")
        |> UserAuth.log_in_user(user)

      {:error, :not_found} ->
        conn
        |> put_flash(:error, "That link is invalid or has expired.")
        |> redirect(to: ~p"/admin/sign-in")
    end
  end

  def delete(conn, _params) do
    conn
    |> put_flash(:info, "Signed out.")
    |> UserAuth.log_out_user()
  end
end
