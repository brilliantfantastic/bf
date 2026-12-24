defmodule BrilliantFantastic.Connections.EncryptedTest do
  use BrilliantFantastic.DataCase, async: true

  import BrilliantFantastic.ConnectionsFixtures

  alias BrilliantFantastic.Connections.{Connection, Encrypted}

  test "tokens round-trip through the database and aren't stored in plain text" do
    connection = linkedin_connection_fixture()

    assert Repo.get!(Connection, connection.id).credentials == %{
             "access_token" => "linkedin-token"
           }

    %{rows: [[stored]]} =
      Repo.query!("SELECT credentials FROM connections WHERE id = $1", [connection.id])

    refute stored =~ "linkedin-token"
  end

  test "a value that no longer decrypts loads as nil" do
    assert Encrypted.load("not a token") == {:ok, nil}
  end
end
