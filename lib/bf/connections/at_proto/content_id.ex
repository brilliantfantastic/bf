defmodule BrilliantFantastic.Connections.AtProto.ContentId do
  @moduledoc """
  The content ID (CID) the AT Protocol gives a record: its DAG-CBOR encoding,
  hashed with SHA-256, as a base32 CIDv1 string such as `bafyrei…`.

  A reply has to name its parent's CID, so a whole thread can only go out
  in one `applyWrites` call if the CIDs are worked out before sending.

  Only what posts hold is encoded: maps with string keys, lists, strings,
  integers, booleans and `nil`. A `%{"$link" => cid}` map is a link to
  other content (a blob's `ref`) and a `%{"$bytes" => base64}` map is raw
  bytes, as in atproto's JSON. Floats aren't allowed in records.
  """

  # CIDv1, the dag-cbor codec, a 32-byte SHA-256 multihash.
  @prefix <<0x01, 0x71, 0x12, 0x20>>

  @doc "The CID of a record, as a JSON-style map."
  @spec of(map()) :: String.t()
  def of(record) do
    digest = :crypto.hash(:sha256, encode(record))
    "b" <> Base.encode32(@prefix <> digest, case: :lower, padding: false)
  end

  @doc """
  A record's DAG-CBOR encoding: the bytes its content ID is a hash of.
  The same contents always encode to the same bytes, whatever order their
  keys came in, so the hash works as a key for the content itself.
  """
  @spec encode(term()) :: binary()
  def encode(%{"$link" => cid} = map) when map_size(map) == 1 do
    "b" <> base32 = cid
    bytes = Base.decode32!(base32, case: :lower, padding: false)
    # Tag 42 holds a CID as bytes, after a zero byte.
    <<0xD8, 42>> <> header(2, byte_size(bytes) + 1) <> <<0>> <> bytes
  end

  def encode(%{"$bytes" => base64} = map) when map_size(map) == 1 do
    bytes = Base.decode64!(base64, padding: false)
    header(2, byte_size(bytes)) <> bytes
  end

  def encode(map) when is_map(map) do
    pairs =
      map
      |> Enum.map(fn {key, value} -> {to_string(key), value} end)
      # Shorter keys first, then bytewise.
      |> Enum.sort_by(fn {key, _value} -> {byte_size(key), key} end)

    header(5, length(pairs)) <>
      Enum.map_join(pairs, fn {key, value} -> encode(key) <> encode(value) end)
  end

  def encode(list) when is_list(list),
    do: header(4, length(list)) <> Enum.map_join(list, &encode/1)

  def encode(string) when is_binary(string), do: header(3, byte_size(string)) <> string
  def encode(integer) when is_integer(integer) and integer >= 0, do: header(0, integer)
  def encode(integer) when is_integer(integer), do: header(1, -1 - integer)
  def encode(false), do: <<0xF4>>
  def encode(true), do: <<0xF5>>
  def encode(nil), do: <<0xF6>>

  # A CBOR item's major type and length (or value), in the fewest bytes.
  defp header(major, n) when n < 24, do: <<major::3, n::5>>
  defp header(major, n) when n < 0x100, do: <<major::3, 24::5, n::8>>
  defp header(major, n) when n < 0x10000, do: <<major::3, 25::5, n::16>>
  defp header(major, n) when n < 0x100000000, do: <<major::3, 26::5, n::32>>
  defp header(major, n), do: <<major::3, 27::5, n::64>>
end
