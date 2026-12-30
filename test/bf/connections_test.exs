defmodule BrilliantFantastic.ConnectionsTest do
  use BrilliantFantastic.DataCase, async: true

  import BrilliantFantastic.ConnectionsFixtures

  alias BrilliantFantastic.Connections
  alias BrilliantFantastic.Connections.AtProto
  alias BrilliantFantastic.Connections.LinkedIn

  describe "connect_bluesky/0" do
    test "signs in with the handle and app password and saves the session" do
      Req.Test.stub(AtProto, fn conn ->
        case {conn.host, conn.request_path} do
          {"bsky.social", "/xrpc/com.atproto.server.createSession"} ->
            {:ok, body, conn} = Plug.Conn.read_body(conn)

            assert Jason.decode!(body) == %{
                     "identifier" => "bf.lol",
                     "password" => "test-app-password"
                   }

            Req.Test.json(conn, bluesky_session_body())

          {"pds.example.com", "/xrpc/app.bsky.actor.getProfile"} ->
            assert conn.query_params == %{"actor" => "did:plc:jamie"}
            assert [<<"Bearer ", _jwt::binary>>] = Plug.Conn.get_req_header(conn, "authorization")

            Req.Test.json(conn, %{
              "displayName" => "Brilliant Fantastic",
              "avatar" => "https://cdn.bsky.app/img/avatar/plain/did:plc:jamie/abc@jpeg"
            })
        end
      end)

      assert {:ok, connection} = Connections.connect_bluesky()
      assert connection.account_id == "did:plc:jamie"
      assert connection.account_name == "bf.lol"
      assert connection.display_name == "Brilliant Fantastic"
      assert connection.avatar_url =~ "cdn.bsky.app"
      assert connection.expires_at == nil

      saved = Connections.get_connection(:bluesky)
      assert saved.credentials["service"] == "https://pds.example.com"
      assert saved.credentials["access_jwt"]
      assert saved.credentials["refresh_jwt"]
    end

    test "replaces an existing session" do
      old = bluesky_connection_fixture(%{"access_jwt" => "old"})
      Req.Test.stub(AtProto, &Req.Test.json(&1, bluesky_session_body()))

      assert {:ok, connection} = Connections.connect_bluesky()
      assert connection.id == old.id
      refute Connections.get_connection(:bluesky).credentials["access_jwt"] == "old"
    end

    test "connects without a profile when it can't be read" do
      Req.Test.stub(AtProto, fn conn ->
        case conn.request_path do
          "/xrpc/com.atproto.server.createSession" -> Req.Test.json(conn, bluesky_session_body())
          "/xrpc/app.bsky.actor.getProfile" -> Plug.Conn.send_resp(conn, 502, "")
        end
      end)

      assert {:ok, connection} = Connections.connect_bluesky()
      assert connection.account_name == "bf.lol"
      assert connection.display_name == nil
      assert connection.avatar_url == nil
    end

    test "reports a refused app password" do
      Req.Test.stub(AtProto, fn conn ->
        conn
        |> Plug.Conn.put_status(401)
        |> Req.Test.json(%{"error" => "AuthenticationRequired"})
      end)

      assert Connections.connect_bluesky() == {:error, :unauthorized}
      assert Connections.get_connection(:bluesky) == nil
    end
  end

  describe "bluesky_session/1" do
    test "uses the saved session while its access token is fresh" do
      connection = bluesky_connection_fixture()
      Req.Test.stub(AtProto, fn _conn -> flunk("no request expected") end)

      assert {:ok, %{id: id}} = Connections.bluesky_session()
      assert id == connection.id
    end

    test "renews an expired access token with the refresh token, at the PDS" do
      bluesky_connection_fixture(%{
        "access_jwt" => jwt(DateTime.add(DateTime.utc_now(), -1, :minute)),
        "refresh_jwt" => "refresh-token"
      })

      Req.Test.stub(AtProto, fn conn ->
        assert conn.host == "pds.example.com"
        assert conn.request_path == "/xrpc/com.atproto.server.refreshSession"
        assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer refresh-token"]
        Req.Test.json(conn, bluesky_session_body(%{"refreshJwt" => "new-refresh-token"}))
      end)

      assert {:ok, connection} = Connections.bluesky_session()
      assert connection.credentials["refresh_jwt"] == "new-refresh-token"
    end

    test "signs in again when the refresh token stops working" do
      bluesky_connection_fixture(%{"access_jwt" => "unreadable"})

      Req.Test.expect(AtProto, 2, fn conn ->
        case conn.request_path do
          "/xrpc/com.atproto.server.refreshSession" ->
            conn
            |> Plug.Conn.put_status(400)
            |> Req.Test.json(%{"error" => "ExpiredToken"})

          "/xrpc/com.atproto.server.createSession" ->
            Req.Test.json(conn, bluesky_session_body(%{"refreshJwt" => "signed-in-again"}))
        end
      end)

      assert {:ok, connection} = Connections.bluesky_session()
      assert connection.credentials["refresh_jwt"] == "signed-in-again"
    end

    test "needs a reconnect when the app password is refused too" do
      Req.Test.stub(AtProto, fn conn ->
        conn
        |> Plug.Conn.put_status(401)
        |> Req.Test.json(%{"error" => "AuthenticationRequired"})
      end)

      assert Connections.bluesky_session() == {:error, :reconnect_needed}
    end

    test "passes on an outage without asking for a reconnect" do
      bluesky_connection_fixture(%{"access_jwt" => "unreadable"})
      Req.Test.stub(AtProto, &Req.Test.transport_error(&1, :timeout))

      assert {:error, %Req.TransportError{reason: :timeout}} = Connections.bluesky_session()
    end
  end

  describe "connect_linkedin/3" do
    test "saves the token, its expiry and the member URN" do
      now = ~U[2026-12-23 12:00:00Z]

      Req.Test.stub(LinkedIn, fn conn ->
        case {conn.host, conn.request_path} do
          {"www.linkedin.com", "/oauth/v2/accessToken"} ->
            {:ok, body, conn} = Plug.Conn.read_body(conn)

            assert %{
                     "grant_type" => "authorization_code",
                     "code" => "the-code",
                     "redirect_uri" => "http://localhost/callback",
                     "client_id" => "test-client-id",
                     "client_secret" => "test-client-secret"
                   } = URI.decode_query(body)

            Req.Test.json(conn, %{
              "access_token" => "linkedin-token",
              "expires_in" => 5_184_000,
              "scope" => "openid,profile,w_member_social"
            })

          {"api.linkedin.com", "/v2/userinfo"} ->
            assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer linkedin-token"]

            Req.Test.json(conn, %{
              "sub" => "abc123",
              "name" => "Jamie Wright",
              "picture" => "https://media.licdn.com/dms/image/abc"
            })
        end
      end)

      assert {:ok, connection} =
               Connections.connect_linkedin("the-code", "http://localhost/callback", now)

      assert connection.account_id == "urn:li:person:abc123"
      assert connection.account_name == "Jamie Wright"
      assert connection.credentials["scope"] == "openid,profile,w_member_social"
      assert connection.display_name == "Jamie Wright"
      assert connection.avatar_url == "https://media.licdn.com/dms/image/abc"
      assert connection.expires_at == ~U[2027-02-21 12:00:00Z]

      assert Connections.get_connection(:linkedin).credentials == %{
               "access_token" => "linkedin-token",
               "scope" => "openid,profile,w_member_social"
             }
    end

    test "saves nothing when LinkedIn refuses the code" do
      Req.Test.stub(LinkedIn, fn conn ->
        conn
        |> Plug.Conn.put_status(400)
        |> Req.Test.json(%{"error" => "invalid_request"})
      end)

      assert {:error, {:http, 400, _body}} =
               Connections.connect_linkedin("bad", "http://localhost/callback")

      assert Connections.get_connection(:linkedin) == nil
    end
  end

  describe "linkedin_authorize_url/2" do
    test "asks for the openid, profile and w_member_social scopes" do
      url = Connections.linkedin_authorize_url("http://localhost/callback", "state-1")

      %URI{host: "www.linkedin.com", path: "/oauth/v2/authorization", query: query} =
        URI.parse(url)

      assert %{
               "response_type" => "code",
               "client_id" => "test-client-id",
               "redirect_uri" => "http://localhost/callback",
               "state" => "state-1",
               "scope" => "openid profile w_member_social"
             } = URI.decode_query(query)
    end

    test "asks to comment too when comments are on" do
      url = LinkedIn.authorize_url("id", "http://localhost/callback", "s", comments: true)
      %URI{query: query} = URI.parse(url)

      assert URI.decode_query(query)["scope"] ==
               "openid profile w_member_social w_member_social_feed"
    end
  end

  describe "linkedin_comments?/1" do
    test "only when the token was granted w_member_social_feed" do
      refute Connections.linkedin_comments?(linkedin_connection_fixture())
      refute Connections.linkedin_comments?(nil)

      assert Connections.linkedin_comments?(%BrilliantFantastic.Connections.Connection{
               credentials: %{"scope" => "openid,profile,w_member_social,w_member_social_feed"}
             })
    end
  end

  describe "reconnect_needed?/2 and days_until_expiry/2" do
    test "counts calendar days to a LinkedIn expiry" do
      now = ~U[2026-12-23 23:00:00Z]
      connection = linkedin_connection_fixture(~U[2026-12-30 01:00:00Z])

      refute Connections.reconnect_needed?(connection, now)
      assert Connections.days_until_expiry(connection, now) == 7
    end

    test "an expired or missing connection needs a reconnect" do
      assert Connections.reconnect_needed?(nil)

      expired = linkedin_connection_fixture(DateTime.add(DateTime.utc_now(), -1, :day))
      assert Connections.reconnect_needed?(expired)
    end

    test "Bluesky never expires that way" do
      connection = bluesky_connection_fixture()
      refute Connections.reconnect_needed?(connection)
      assert Connections.days_until_expiry(connection) == nil
    end
  end

  describe "disconnect/1" do
    test "deletes only that platform's connection" do
      bluesky_connection_fixture()
      linkedin_connection_fixture()

      assert Connections.disconnect(:linkedin) == :ok
      assert Connections.get_connection(:linkedin) == nil
      assert Connections.get_connection(:bluesky)
    end

    test "ends the Bluesky session with its refresh token" do
      bluesky_connection_fixture(%{"refresh_jwt" => "refresh-token"})

      Req.Test.expect(AtProto, fn conn ->
        assert conn.method == "POST"
        assert conn.host == "pds.example.com"
        assert conn.request_path == "/xrpc/com.atproto.server.deleteSession"
        assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer refresh-token"]
        Plug.Conn.send_resp(conn, 200, "")
      end)

      assert Connections.disconnect(:bluesky) == :ok
      assert Connections.get_connection(:bluesky) == nil
    end

    test "still disconnects when Bluesky can't be reached" do
      bluesky_connection_fixture()
      Req.Test.stub(AtProto, &Req.Test.transport_error(&1, :timeout))

      log =
        ExUnit.CaptureLog.capture_log(fn -> assert Connections.disconnect(:bluesky) == :ok end)

      assert log =~ "Couldn't end the Bluesky session"
      assert Connections.get_connection(:bluesky) == nil
    end

    test "does nothing when there's no connection" do
      assert Connections.disconnect(:bluesky) == :ok
    end
  end
end
