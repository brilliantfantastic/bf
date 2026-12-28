defmodule BrilliantFantastic.Thoughts.LinkPreview.CardImageTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Media.Tigris
  alias BrilliantFantastic.Thoughts.LinkPreview.CardImage

  test "store/1 uploads a WebP no wider than 1200 pixels, keyed by its contents" do
    png = Image.new!(2400, 100, color: :red) |> Image.write!(:memory, suffix: ".png")
    test_pid = self()

    Req.Test.stub(Tigris, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test_pid, {:put, conn.request_path, body})
      Plug.Conn.send_resp(conn, 200, "")
    end)

    assert {:ok, "thoughts/cards/" <> file = key} = CardImage.store(png)
    assert String.ends_with?(file, ".webp")

    assert_received {:put, path, webp}
    assert path == "/media.bf.lol/" <> key
    assert {:ok, image} = Image.from_binary(webp)
    assert Image.width(image) == 1200

    # The same image gets the same key.
    assert {:ok, ^key} = CardImage.store(png)
  end

  test "store/1 refuses bytes that aren't an image, without uploading" do
    Req.Test.stub(Tigris, fn _conn -> flunk("uploaded something that isn't an image") end)
    assert {:error, _reason} = CardImage.store("not an image")
  end
end
