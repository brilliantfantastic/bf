defmodule BrilliantFantastic.Connections.AtProto.TimestampId do
  @moduledoc """
  Timestamp IDs (TIDs in the AT Protocol's docs), the record keys posts
  use: 13 characters made from a microsecond timestamp and a random clock
  ID, so they sort by time.

  Choosing a post's key before sending it lets a retry check whether the
  post already went out, and keeps Bluesky from taking it twice.
  """

  import Bitwise

  @alphabet ~c"234567abcdefghijklmnopqrstuvwxyz"
  # A key is 64 bits: a 0, the timestamp, then the clock ID.
  @timestamp_bits 53
  @clock_id_bits 10
  @timestamp_mask (1 <<< @timestamp_bits) - 1
  @clock_ids 1 <<< @clock_id_bits
  # Each character holds 5 bits of it, most significant first. 13 of them
  # make 65 bits, so the first character only ever uses 4.
  @char_bits 5
  @key_length 13
  @char_mask (1 <<< @char_bits) - 1

  @doc """
  `count` keys in increasing order, starting at `time`, a microsecond
  apart and sharing one random clock ID.
  """
  @spec generate(pos_integer(), DateTime.t()) :: [String.t()]
  def generate(count, time \\ DateTime.utc_now()) do
    micros = DateTime.to_unix(time, :microsecond)
    clock_id = :rand.uniform(@clock_ids) - 1

    for n <- 0..(count - 1), do: encode(micros + n, clock_id)
  end

  @doc "The key for a microsecond timestamp and a clock ID (0–1023)."
  @spec encode(non_neg_integer(), 0..1023) :: String.t()
  def encode(micros, clock_id) do
    value = (micros &&& @timestamp_mask) <<< @clock_id_bits ||| clock_id

    for index <- (@key_length - 1)..0//-1, into: "" do
      <<Enum.at(@alphabet, value >>> (index * @char_bits) &&& @char_mask)>>
    end
  end
end
