defmodule BrilliantFantastic.Thoughts.LinkPreviewTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Media.Tigris
  alias BrilliantFantastic.Thoughts.LinkPreview

  @page """
  <html><head>
    <title>Fallback title</title>
    <meta property="og:title" content="Tom &amp; Jerry&#39;s &#x201C;Big&#x201D; Day">
    <meta name='description' content='A plain description'>
    <meta content="/images/card.png" property="og:image" />
  </head><body></body></html>
  """

  describe "parse/2" do
    test "reads Open Graph tags, decoding entities and resolving the image" do
      assert LinkPreview.parse(@page, "https://example.com/posts/1") == %{
               url: "https://example.com/posts/1",
               title: "Tom & Jerry's “Big” Day",
               description: "A plain description",
               image_url: "https://example.com/images/card.png"
             }
    end

    test "falls back to the <title> tag" do
      preview = LinkPreview.parse("<title>\n  Just a title </title>", "https://example.com")
      assert preview.title == "Just a title"
      assert preview.description == ""
      assert preview.image_url == nil
    end
  end

  describe "fetch/1" do
    test "reads the page with Req" do
      Req.Test.stub(LinkPreview, fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("text/html")
        |> Plug.Conn.send_resp(200, @page)
      end)

      assert {:ok, %{title: "Tom & Jerry's “Big” Day"}} =
               LinkPreview.fetch("https://example.com/posts/1")
    end

    test "gives no preview for a page without a title, or one that isn't HTML" do
      Req.Test.stub(LinkPreview, fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("text/html")
        |> Plug.Conn.send_resp(200, "<p>nothing</p>")
      end)

      assert LinkPreview.fetch("https://example.com") == {:error, :no_preview}

      Req.Test.stub(LinkPreview, &Req.Test.json(&1, %{}))
      assert LinkPreview.fetch("https://example.com") == {:error, :not_html}
    end

    test "refuses addresses that aren't web pages" do
      assert LinkPreview.fetch("file:///etc/passwd") == {:error, :not_a_web_address}
    end
  end

  describe "card/1" do
    test "copies the image to the media bucket as WebP, keyed by its contents" do
      png = Image.new!(20, 10, color: :red) |> Image.write!(:memory, suffix: ".png")

      Req.Test.stub(LinkPreview, fn
        %{request_path: "/images/card.png"} = conn ->
          conn |> Plug.Conn.put_resp_content_type("image/png") |> Plug.Conn.send_resp(200, png)

        conn ->
          conn |> Plug.Conn.put_resp_content_type("text/html") |> Plug.Conn.send_resp(200, @page)
      end)

      test_pid = self()

      Req.Test.stub(Tigris, fn conn ->
        send(test_pid, {:put, conn.request_path, Plug.Conn.get_req_header(conn, "content-type")})
        Plug.Conn.send_resp(conn, 200, "")
      end)

      assert {:ok, %{image_key: "thoughts/cards/" <> _ = key}} =
               LinkPreview.card("https://example.com/posts/1")

      assert String.ends_with?(key, ".webp")
      assert_received {:put, path, ["image/webp"]}
      assert path == "/media.bf.lol/" <> key
    end

    test "keeps the card without an image when the image can't be copied" do
      Req.Test.stub(LinkPreview, fn
        %{request_path: "/images/card.png"} = conn ->
          Plug.Conn.send_resp(conn, 404, "")

        conn ->
          conn |> Plug.Conn.put_resp_content_type("text/html") |> Plug.Conn.send_resp(200, @page)
      end)

      ExUnit.CaptureLog.capture_log(fn ->
        assert {:ok, %{image_key: nil, title: "Tom & Jerry's “Big” Day"}} =
                 LinkPreview.card("https://example.com/posts/1")
      end)
    end
  end
end
