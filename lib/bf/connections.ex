defmodule BrilliantFantastic.Connections do
  @moduledoc """
  The site's sign-ins to Bluesky and LinkedIn, used to send Echoes.

  The Bluesky handle is `config :bf, :bluesky`; the app password and the
  LinkedIn client ID and secret are secrets, read from the environment in
  `config/runtime.exs`. The tokens they produce are kept, encrypted, in the
  `connections` table.
  """
  import Ecto.Query, warn: false

  require Logger

  alias BrilliantFantastic.Connections.{AtProto, Connection, LinkedIn}
  alias BrilliantFantastic.Repo

  # Renew the Bluesky access token when it has less than this left.
  @refresh_margin_seconds 60

  @doc "The connection to a platform, or `nil` if there isn't one."
  @spec get_connection(:bluesky | :linkedin) :: Connection.t() | nil
  def get_connection(platform), do: Repo.get_by(Connection, platform: platform)

  @doc """
  Whether a platform's secrets are set, so connecting can work.
  """
  @spec configured?(:bluesky | :linkedin) :: boolean()
  def configured?(:bluesky), do: present?(bluesky_config()[:app_password])

  def configured?(:linkedin),
    do: present?(linkedin_config()[:client_id]) and present?(linkedin_config()[:client_secret])

  @doc """
  Whether the connection needs an admin to connect again: there is none, its
  tokens can't be read, or they have expired.
  """
  @spec reconnect_needed?(Connection.t() | nil, DateTime.t()) :: boolean()
  def reconnect_needed?(connection, now \\ DateTime.utc_now())
  def reconnect_needed?(nil, _now), do: true
  def reconnect_needed?(%Connection{credentials: nil}, _now), do: true
  def reconnect_needed?(%Connection{expires_at: nil}, _now), do: false

  def reconnect_needed?(%Connection{expires_at: expires_at}, now),
    do: DateTime.compare(expires_at, now) != :gt

  @doc """
  Whole days until the connection expires, counted in calendar days (UTC),
  or `nil` if it doesn't expire.
  """
  @spec days_until_expiry(Connection.t(), DateTime.t()) :: integer() | nil
  def days_until_expiry(connection, now \\ DateTime.utc_now())
  def days_until_expiry(%Connection{expires_at: nil}, _now), do: nil

  def days_until_expiry(%Connection{expires_at: expires_at}, now),
    do: Date.diff(DateTime.to_date(expires_at), DateTime.to_date(now))

  @doc """
  Forgets a platform's connection, so Echoes stop going there until an admin
  connects again.

  The Bluesky session is ended on Bluesky first. LinkedIn offers apps no way
  to revoke a token; it lapses when it expires, or an admin can remove the app
  in LinkedIn's settings. The connection is deleted either way: a failed
  revoke is logged, not a reason to keep the connection.
  """
  @spec disconnect(:bluesky | :linkedin) :: :ok
  def disconnect(platform) do
    with %Connection{} = connection <- get_connection(platform) do
      revoke(connection)
      Repo.delete!(connection)
    end

    :ok
  end

  defp revoke(%Connection{platform: :bluesky, credentials: %{} = credentials}) do
    case AtProto.delete_session(credentials["service"], credentials["refresh_jwt"]) do
      :ok -> :ok
      {:error, reason} -> Logger.warning("Couldn't end the Bluesky session: #{inspect(reason)}")
    end
  end

  defp revoke(_connection), do: :ok

  ## Bluesky

  @doc """
  Signs in to Bluesky with the app password and saves the session, with
  the account's display name and avatar. A profile that can't be read is
  left as it was; it only dresses up the composer's previews.
  """
  @spec connect_bluesky() :: {:ok, Connection.t()} | {:error, :not_configured | term()}
  def connect_bluesky do
    with {:ok, session} <- sign_in_bluesky() do
      session
      |> bluesky_attrs()
      |> Map.merge(bluesky_profile(session))
      |> then(&save(:bluesky, &1))
    end
  end

  defp sign_in_bluesky do
    config = bluesky_config()

    if configured?(:bluesky),
      do: AtProto.create_session(config[:service], config[:handle], config[:app_password]),
      else: {:error, :not_configured}
  end

  defp bluesky_profile(session) do
    case AtProto.get_profile(session["service"], session["access_jwt"], session["did"]) do
      {:ok, profile} ->
        %{display_name: blank_to_nil(profile["displayName"]), avatar_url: profile["avatar"]}

      {:error, reason} ->
        Logger.info("Couldn't read the Bluesky profile: #{inspect(reason)}")
        %{}
    end
  end

  @doc """
  A Bluesky connection whose access token is good for at least another
  minute, renewing it first if needed: with the refresh token, or if that
  has stopped working, by signing in again with the app password.

  Returns `{:error, :reconnect_needed}` when neither works, for an Echo to
  fail without retrying.
  """
  @spec bluesky_session(DateTime.t()) :: {:ok, Connection.t()} | {:error, term()}
  def bluesky_session(now \\ DateTime.utc_now()) do
    case get_connection(:bluesky) do
      %Connection{credentials: %{} = credentials} = connection ->
        if fresh?(credentials["access_jwt"], now),
          do: {:ok, connection},
          else: refresh_bluesky(credentials)

      _missing ->
        sign_in_again()
    end
  end

  defp refresh_bluesky(credentials) do
    case AtProto.refresh_session(credentials["service"], credentials["refresh_jwt"]) do
      {:ok, session} -> save_bluesky(session)
      {:error, :unauthorized} -> sign_in_again()
      {:error, reason} -> {:error, reason}
    end
  end

  # Signing in again keeps the profile saved when an admin connected.
  defp sign_in_again do
    case sign_in_bluesky() do
      {:ok, session} ->
        save_bluesky(session)

      {:error, reason} when reason in [:unauthorized, :not_configured] ->
        {:error, :reconnect_needed}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp fresh?(jwt, now) when is_binary(jwt) do
    case AtProto.expires_at(jwt) do
      nil -> false
      expires_at -> DateTime.diff(expires_at, now) > @refresh_margin_seconds
    end
  end

  defp fresh?(_jwt, _now), do: false

  defp save_bluesky(session), do: save(:bluesky, bluesky_attrs(session))

  defp bluesky_attrs(session) do
    %{
      account_id: session["did"],
      account_name: session["handle"],
      credentials: Map.take(session, ["service", "access_jwt", "refresh_jwt"]),
      expires_at: nil
    }
  end

  @doc """
  The DID of a Bluesky handle, `nil` when no account has it, or an error
  when the lookup fails. Needs no sign-in.
  """
  @spec resolve_bluesky_handle(String.t()) :: {:ok, String.t() | nil} | {:error, term()}
  def resolve_bluesky_handle(handle) do
    case AtProto.resolve_handle(bluesky_config()[:service], handle) do
      {:ok, did} -> {:ok, did}
      {:error, :not_found} -> {:ok, nil}
      {:error, reason} -> {:error, reason}
    end
  end

  ## LinkedIn

  @doc "The LinkedIn page that starts the OAuth flow."
  @spec linkedin_authorize_url(String.t(), String.t()) :: String.t()
  def linkedin_authorize_url(redirect_uri, state),
    do:
      LinkedIn.authorize_url(linkedin_config()[:client_id], redirect_uri, state,
        comments: linkedin_config()[:comments] == true
      )

  @doc """
  Finishes the LinkedIn OAuth flow: trades the code for a token, looks up
  the member, and saves the token, the scope it was granted, its expiry,
  the member URN, and their name and picture.
  """
  @spec connect_linkedin(String.t(), String.t(), DateTime.t()) ::
          {:ok, Connection.t()} | {:error, term()}
  def connect_linkedin(code, redirect_uri, now \\ DateTime.utc_now()) do
    config = linkedin_config()

    with {:ok, %{"access_token" => token, "expires_in" => expires_in} = grant} <-
           LinkedIn.exchange_code(code, redirect_uri, config[:client_id], config[:client_secret]),
         {:ok, %{"sub" => member_id} = member} <- LinkedIn.userinfo(token) do
      save(:linkedin, %{
        account_id: "urn:li:person:" <> member_id,
        account_name: member["name"],
        display_name: member["name"],
        avatar_url: member["picture"],
        credentials: %{"access_token" => token, "scope" => grant["scope"]},
        expires_at: now |> DateTime.add(expires_in, :second) |> DateTime.truncate(:second)
      })
    end
  end

  @doc """
  Whether the LinkedIn connection was granted the permission to comment,
  so a follow-up can be a comment on the post it follows.
  """
  @spec linkedin_comments?(Connection.t() | nil) :: boolean()
  def linkedin_comments?(%Connection{credentials: %{} = credentials}),
    do: LinkedIn.comments?(credentials["scope"])

  def linkedin_comments?(_connection), do: false

  @doc """
  The LinkedIn connection, if its token hasn't expired. Returns
  `{:error, :reconnect_needed}` otherwise, for an Echo to fail without
  retrying.
  """
  @spec linkedin_session(DateTime.t()) :: {:ok, Connection.t()} | {:error, :reconnect_needed}
  def linkedin_session(now \\ DateTime.utc_now()) do
    connection = get_connection(:linkedin)

    if reconnect_needed?(connection, now),
      do: {:error, :reconnect_needed},
      else: {:ok, connection}
  end

  ## Helpers

  # Not logged: Ecto logs the values it writes as they were before they're
  # encrypted, which would put the tokens in the log.
  defp save(platform, attrs) do
    (get_connection(platform) || %Connection{platform: platform})
    |> Connection.changeset(attrs)
    |> Repo.insert_or_update(log: false)
  end

  defp bluesky_config, do: Application.get_env(:bf, :bluesky, [])
  defp linkedin_config, do: Application.get_env(:bf, :linkedin, [])

  defp present?(value), do: is_binary(value) and value != ""

  defp blank_to_nil(value), do: if(present?(value), do: value)
end
