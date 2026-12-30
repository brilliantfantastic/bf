defmodule BrilliantFantastic.Media.BucketTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Media.{Bucket, Tigris}

  @opts [
    bucket: "media.example",
    endpoint: "https://storage.example",
    access_key_id: "test-key",
    secret_access_key: "test-secret"
  ]

  test "put/4 sends a signed PUT to the key, with type and long caching" do
    Req.Test.stub(Tigris, fn conn ->
      assert conn.method == "PUT"
      assert conn.request_path == "/media.example/thoughts/1-1.webp"
      assert ["AWS4-HMAC-SHA256 " <> _] = Plug.Conn.get_req_header(conn, "authorization")
      assert Plug.Conn.get_req_header(conn, "content-type") == ["image/webp"]

      assert ["public, max-age=31536000, immutable"] =
               Plug.Conn.get_req_header(conn, "cache-control")

      assert {:ok, "image bytes", conn} = Plug.Conn.read_body(conn)
      Plug.Conn.send_resp(conn, 200, "")
    end)

    assert Bucket.put("thoughts/1-1.webp", "image bytes", "image/webp", @opts) == :ok
  end

  test "put/4 reports a refused upload" do
    Req.Test.stub(Tigris, &Plug.Conn.send_resp(&1, 403, "denied"))
    assert {:error, {:http, 403, "denied"}} = Bucket.put("k", "", "text/plain", @opts)
  end

  test "exists?/2 checks the key with a HEAD request" do
    Req.Test.stub(Tigris, fn conn ->
      assert conn.method == "HEAD"
      status = if conn.request_path == "/media.example/there.webp", do: 200, else: 404
      Plug.Conn.send_resp(conn, status, "")
    end)

    assert Bucket.exists?("there.webp", @opts) == {:ok, true}
    assert Bucket.exists?("missing.webp", @opts) == {:ok, false}
  end

  test "delete/2 sends a signed DELETE to the key" do
    Req.Test.stub(Tigris, fn conn ->
      assert conn.method == "DELETE"
      assert conn.request_path == "/media.example/thoughts/photos/a.jpg"
      assert ["AWS4-HMAC-SHA256 " <> _] = Plug.Conn.get_req_header(conn, "authorization")
      Plug.Conn.send_resp(conn, 204, "")
    end)

    assert Bucket.delete("thoughts/photos/a.jpg", @opts) == :ok
  end

  test "delete/2 takes a key that's already gone as deleted" do
    Req.Test.stub(Tigris, &Plug.Conn.send_resp(&1, 404, "NoSuchKey"))
    assert Bucket.delete("gone.jpg", @opts) == :ok
  end

  test "delete/2 reports a refused delete" do
    Req.Test.stub(Tigris, &Plug.Conn.send_resp(&1, 403, "denied"))
    assert {:error, {:http, 403, "denied"}} = Bucket.delete("k", @opts)
  end
end
