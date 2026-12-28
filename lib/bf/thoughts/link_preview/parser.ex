defmodule BrilliantFantastic.Thoughts.LinkPreview.Parser do
  @moduledoc """
  Reads a link card's details from a page's HTML: its Open Graph tags,
  falling back to its Twitter tags, its description and its `<title>`.

  It reads only the `<meta>` and `<title>` tags, with regular expressions
  rather than a full HTML parser, which is all a card needs.
  """

  @max_title 300
  @max_description 1000

  @type preview :: %{
          url: String.t(),
          title: String.t(),
          description: String.t(),
          image_url: String.t() | nil
        }

  @doc """
  The preview a page's HTML gives. `url` is the page's address, used to
  make a relative image address whole. The title is `""` when the page
  has none.
  """
  @spec parse(String.t(), String.t()) :: preview()
  def parse(html, url) do
    tags = meta_tags(html)
    pick = fn names -> Enum.find_value(names, "", &present(tags[&1])) end

    image =
      case pick.(["og:image:secure_url", "og:image", "og:image:url", "twitter:image"]) do
        "" -> nil
        image -> url |> URI.merge(image) |> to_string()
      end

    %{
      url: url,
      title:
        (present(pick.(["og:title", "twitter:title"])) || title_tag(html) || "")
        |> String.slice(0, @max_title),
      description:
        pick.(["og:description", "twitter:description", "description"])
        |> String.slice(0, @max_description),
      image_url: image
    }
  end

  # Every <meta> tag's property or name, lowercased, with its content. The
  # first tag with a name wins.
  defp meta_tags(html) do
    ~r/<meta\s[^>]*>/i
    |> Regex.scan(html)
    |> Enum.reduce(%{}, fn [tag], tags ->
      attrs = attributes(tag)

      case {attrs["property"] || attrs["name"], attrs["content"]} do
        {name, content} when is_binary(name) and is_binary(content) ->
          Map.put_new(tags, String.downcase(name), decode(content))

        _ ->
          tags
      end
    end)
  end

  defp attributes(tag) do
    ~r/([a-zA-Z:_-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/
    |> Regex.scan(tag)
    |> Map.new(fn [_all, name | values] ->
      {String.downcase(name), Enum.find(values, "", &(&1 != ""))}
    end)
  end

  defp title_tag(html) do
    case Regex.run(~r/<title[^>]*>(.*?)<\/title>/is, html) do
      [_, title] -> title |> decode() |> present()
      nil -> nil
    end
  end

  @entities %{
    "amp" => "&",
    "lt" => "<",
    "gt" => ">",
    "quot" => "\"",
    "apos" => "'",
    "nbsp" => " ",
    "mdash" => "—",
    "ndash" => "–",
    "hellip" => "…",
    "rsquo" => "’",
    "lsquo" => "‘",
    "rdquo" => "”",
    "ldquo" => "“"
  }

  defp decode(text) do
    ~r/&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);/
    |> Regex.replace(text, fn whole, entity ->
      case entity do
        "#x" <> hex -> codepoint(String.to_integer(hex, 16), whole)
        "#" <> decimal -> codepoint(String.to_integer(decimal), whole)
        name -> Map.get(@entities, name, whole)
      end
    end)
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  defp codepoint(code, whole) do
    <<code::utf8>>
  rescue
    ArgumentError -> whole
  end

  defp present(value) when is_binary(value) and value != "", do: value
  defp present(_value), do: nil
end
