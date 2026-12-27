defmodule BrilliantFantastic.Accounts do
  @moduledoc """
  Sign-in for the admins. There are no passwords and no registration: an
  address in `config :bf, :admin_emails` asks for a magic link, and following
  it starts a session that lasts about 60 days.
  """

  import Ecto.Query, warn: false
  alias BrilliantFantastic.Repo

  alias BrilliantFantastic.Accounts.{User, UserNotifier, UserToken}

  @doc """
  The addresses allowed to sign in, from the comma-separated
  `config :bf, :admin_emails`, trimmed and lowercased.
  """
  @spec admin_emails() :: [String.t()]
  def admin_emails do
    :bf
    |> Application.fetch_env!(:admin_emails)
    |> String.split(",")
    |> Enum.map(&normalize/1)
    |> Enum.reject(&(&1 == ""))
  end

  @doc """
  Returns true when `email` is an admin address, ignoring case and
  surrounding spaces.
  """
  def admin_email?(email) when is_binary(email) do
    normalize(email) in admin_emails()
  end

  def admin_email?(_), do: false

  defp normalize(email), do: email |> String.trim() |> String.downcase()

  @doc """
  Emails a sign-in link to `email` if it is an admin address, creating its
  user row the first time. Any other address sends nothing. Always returns
  `:ok`, so callers can't tell the two apart.
  """
  def deliver_sign_in_link(email, magic_link_url_fun) when is_function(magic_link_url_fun, 1) do
    if admin_email?(email) do
      user = get_or_create_admin!(normalize(email))
      {encoded_token, user_token} = UserToken.build_email_token(user, "login")
      Repo.insert!(user_token)
      {:ok, _email} = UserNotifier.deliver_sign_in_link(user, magic_link_url_fun.(encoded_token))
    end

    :ok
  end

  defp get_or_create_admin!(email) do
    Repo.get_by(User, email: email) ||
      Repo.insert!(User.email_changeset(%User{}, %{email: email}))
  end

  @doc """
  Gets the admin user for a magic link token without using it up, or nil.
  """
  def get_user_by_magic_link_token(token) do
    with {:ok, query} <- UserToken.verify_magic_link_token_query(token),
         {%User{} = user, _token} <- Repo.one(query),
         true <- admin_email?(user.email) do
      user
    else
      _ -> nil
    end
  end

  @doc """
  Signs in with a magic link token, using it up.
  """
  def sign_in_by_magic_link(token) do
    with {:ok, query} <- UserToken.verify_magic_link_token_query(token),
         {%User{} = user, user_token} <- Repo.one(query),
         true <- admin_email?(user.email) do
      Repo.delete!(user_token)
      {:ok, user}
    else
      _ -> {:error, :not_found}
    end
  end

  ## Session

  @doc """
  Generates a session token.
  """
  def generate_user_session_token(user) do
    {token, user_token} = UserToken.build_session_token(user)
    Repo.insert!(user_token)
    token
  end

  @doc """
  Gets the user with the given signed token.

  Returns `{user, token_inserted_at}` while the token is valid and the user is
  still an admin address, otherwise nil. Taking an address out of
  `:admin_emails` ends every session for it.
  """
  def get_user_by_session_token(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)

    case Repo.one(query) do
      {%User{} = user, _inserted_at} = found -> if admin_email?(user.email), do: found
      nil -> nil
    end
  end

  @doc """
  Deletes the signed token with the given context.
  """
  def delete_user_session_token(token) do
    UserToken |> where(token: ^token, context: "session") |> Repo.delete_all()
    :ok
  end
end
