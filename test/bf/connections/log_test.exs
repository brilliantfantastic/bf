defmodule BrilliantFantastic.Connections.LogTest do
  # Not async: it lowers the log level for every process while it runs.
  use BrilliantFantastic.DataCase, async: false

  import BrilliantFantastic.ConnectionsFixtures
  import ExUnit.CaptureLog

  alias BrilliantFantastic.Connections
  alias BrilliantFantastic.Connections.AtProto

  setup do
    # Ecto logs queries at debug, below the tests' usual level.
    level = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: level) end)
  end

  test "saving a session keeps its tokens out of the log" do
    body =
      bluesky_session_body(%{"accessJwt" => "secret-access", "refreshJwt" => "secret-refresh"})

    Req.Test.stub(AtProto, &Req.Test.json(&1, body))

    log = capture_log(fn -> assert {:ok, _connection} = Connections.connect_bluesky() end)

    assert log =~ ~s|FROM "connections"|
    refute log =~ "secret-access"
    refute log =~ "secret-refresh"
  end
end
