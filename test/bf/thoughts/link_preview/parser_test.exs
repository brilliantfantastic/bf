defmodule BrilliantFantastic.Thoughts.LinkPreview.ParserTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Thoughts.LinkPreview.Parser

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
      assert Parser.parse(@page, "https://example.com/posts/1") == %{
               url: "https://example.com/posts/1",
               title: "Tom & Jerry's “Big” Day",
               description: "A plain description",
               image_url: "https://example.com/images/card.png"
             }
    end

    test "falls back to the <title> tag" do
      preview = Parser.parse("<title>\n  Just a title </title>", "https://example.com")
      assert preview.title == "Just a title"
      assert preview.description == ""
      assert preview.image_url == nil
    end
  end

  test "prefers og: tags over Twitter tags, and the first of each" do
    html = """
    <meta name="twitter:title" content="Twitter title">
    <meta property="og:title" content="First">
    <meta property="og:title" content="Second">
    """

    assert Parser.parse(html, "https://example.com").title == "First"
  end

  test "keeps an entity it doesn't know, and squeezes whitespace" do
    html = ~s(<meta property="og:title" content="  A &bogus;\n  title ">)
    assert Parser.parse(html, "https://example.com").title == "A &bogus; title"
  end
end
