defmodule Mix.Tasks.Bf.Media.UploadTest do
  # Sets environment variables, so not async
  use ExUnit.Case, async: false

  alias BrilliantFantastic.Media.Bucket

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "thoughts/avatars"))
    File.write!(Path.join(dir, "thoughts/1-1.webp"), "new photo")
    File.write!(Path.join(dir, "thoughts/avatars/a.webp"), "old avatar")

    System.put_env("TIGRIS_ACCESS_KEY_ID", "test-key")
    System.put_env("TIGRIS_SECRET_ACCESS_KEY", "test-secret")

    on_exit(fn ->
      System.delete_env("TIGRIS_ACCESS_KEY_ID")
      System.delete_env("TIGRIS_SECRET_ACCESS_KEY")
    end)

    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    :ok
  end

  test "uploads files the bucket doesn't have yet, at their media keys", %{tmp_dir: dir} do
    test_pid = self()

    Req.Test.stub(Bucket, fn conn ->
      case {conn.method, conn.request_path} do
        {"HEAD", "/media.bf.lol/thoughts/avatars/a.webp"} ->
          Plug.Conn.send_resp(conn, 200, "")

        {"HEAD", _} ->
          Plug.Conn.send_resp(conn, 404, "")

        {"PUT", path} ->
          {:ok, body, conn} = Plug.Conn.read_body(conn)
          send(test_pid, {:put, path, Plug.Conn.get_req_header(conn, "content-type"), body})
          Plug.Conn.send_resp(conn, 200, "")
      end
    end)

    Req.Test.allow(Bucket, self(), self())
    Mix.Tasks.Bf.Media.Upload.run(["--source", dir])

    assert_received {:put, "/media.bf.lol/thoughts/1-1.webp", ["image/webp"], "new photo"}
    refute_received {:put, "/media.bf.lol/thoughts/avatars/a.webp", _, _}
    assert_received {:mix_shell, :info, ["Uploaded 1, skipped 1, failed 0"]}
  end

  test "stops without an access key", %{tmp_dir: dir} do
    System.delete_env("TIGRIS_ACCESS_KEY_ID")

    assert_raise Mix.Error, ~r/TIGRIS_ACCESS_KEY_ID/, fn ->
      Mix.Tasks.Bf.Media.Upload.run(["--source", dir])
    end
  end
end
