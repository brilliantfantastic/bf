defmodule BrilliantFantastic.ConnectionsFixtures do
  @moduledoc """
  Connections, and the Bluesky tokens and responses they're made from.
  """
  alias BrilliantFantastic.Connections.Connection
  alias BrilliantFantastic.Repo

  @doc "A JWT-shaped token whose `exp` claim is `expires_at`. Unsigned."
  def jwt(expires_at) do
    payload = Jason.encode!(%{exp: DateTime.to_unix(expires_at)})
    "header." <> Base.url_encode64(payload, padding: false) <> ".signature"
  end

  @doc "A Bluesky createSession or refreshSession response body."
  def bluesky_session_body(attrs \\ %{}) do
    Map.merge(
      %{
        "did" => "did:plc:jamie",
        "handle" => "bf.lol",
        "accessJwt" => jwt(DateTime.add(DateTime.utc_now(), 2, :hour)),
        "refreshJwt" => jwt(DateTime.add(DateTime.utc_now(), 60, :day)),
        "didDoc" => %{
          "service" => [
            %{"id" => "#atproto_pds", "serviceEndpoint" => "https://pds.example.com"}
          ]
        }
      },
      attrs
    )
  end

  @doc "A LinkedIn connection granted the permission to comment."
  def linkedin_commenting_connection_fixture do
    linkedin_connection_fixture(
      DateTime.add(DateTime.utc_now(), 60, :day),
      %{"scope" => "openid,profile,w_member_social,w_member_social_feed"}
    )
  end

  def bluesky_connection_fixture(credentials \\ %{}) do
    Repo.insert!(%Connection{
      platform: :bluesky,
      account_id: "did:plc:jamie",
      account_name: "bf.lol",
      credentials:
        Map.merge(
          %{
            "service" => "https://pds.example.com",
            "access_jwt" => jwt(DateTime.add(DateTime.utc_now(), 2, :hour)),
            "refresh_jwt" => jwt(DateTime.add(DateTime.utc_now(), 60, :day))
          },
          credentials
        )
    })
  end

  def linkedin_connection_fixture(
        expires_at \\ DateTime.add(DateTime.utc_now(), 60, :day),
        credentials \\ %{}
      ) do
    Repo.insert!(%Connection{
      platform: :linkedin,
      account_id: "urn:li:person:abc123",
      account_name: "Jamie Wright",
      credentials: Map.merge(%{"access_token" => "linkedin-token"}, credentials),
      expires_at: DateTime.truncate(expires_at, :second)
    })
  end
end
