defmodule BrilliantFantastic.AccountsFixtures do
  @moduledoc """
  Test helpers for the admin user and its tokens.
  """

  import Ecto.Query

  alias BrilliantFantastic.Accounts
  alias BrilliantFantastic.Accounts.{Scope, User, UserToken}
  alias BrilliantFantastic.Repo

  @doc "The first admin address in config."
  def admin_email, do: hd(Accounts.admin_emails())

  @doc "The user for the first admin address."
  def user_fixture do
    Repo.get_by(User, email: admin_email()) ||
      Repo.insert!(User.email_changeset(%User{}, %{email: admin_email()}))
  end

  @doc "A user whose address is not an admin address."
  def other_user_fixture do
    Repo.insert!(
      User.email_changeset(%User{}, %{email: "someone#{System.unique_integer()}@example.com"})
    )
  end

  def user_scope_fixture, do: Scope.for_user(user_fixture())

  @doc """
  Runs `fun` with a URL builder that marks the token, then pulls the token out
  of the email the test mailer sent to this process.
  """
  def extract_user_token(fun) do
    :ok = fun.(&"[TOKEN]#{&1}[TOKEN]")

    receive do
      {:email, %Swoosh.Email{text_body: body}} ->
        [_, token | _] = String.split(body, "[TOKEN]")
        token
    after
      0 -> raise "no sign-in email was sent"
    end
  end

  def generate_user_magic_link_token(user) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "login")
    Repo.insert!(user_token)
    {encoded_token, user_token.token}
  end

  def override_token_authenticated_at(token, authenticated_at) when is_binary(token) do
    UserToken
    |> where(token: ^token)
    |> Repo.update_all(set: [authenticated_at: authenticated_at])
  end

  def offset_user_token(token, amount_to_add, unit) do
    dt = DateTime.add(DateTime.utc_now(:second), amount_to_add, unit)

    UserToken
    |> where(token: ^token)
    |> Repo.update_all(set: [inserted_at: dt, authenticated_at: dt])
  end
end
