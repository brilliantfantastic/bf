defmodule BrilliantFantastic.Accounts.UserNotifier do
  @moduledoc """
  Sends the admin sign-in email.
  """
  import Swoosh.Email

  alias BrilliantFantastic.Accounts.User
  alias BrilliantFantastic.Mailer

  @doc """
  Delivers a magic link for signing in to `/admin`.
  """
  @spec deliver_sign_in_link(User.t(), String.t()) :: {:ok, Swoosh.Email.t()} | {:error, term()}
  def deliver_sign_in_link(%User{email: email}, url) do
    message =
      new()
      |> to(email)
      |> from({"Brilliant Fantastic", Application.get_env(:bf, :contact_from_email)})
      |> subject("Sign in to Brilliant Fantastic")
      |> text_body("""
      Sign in to the Brilliant Fantastic admin by visiting the link below:

      #{url}

      The link works once and expires in 15 minutes. If you didn't ask for it,
      you can ignore this email.
      """)

    with {:ok, _metadata} <- Mailer.deliver(message) do
      {:ok, message}
    end
  end
end
