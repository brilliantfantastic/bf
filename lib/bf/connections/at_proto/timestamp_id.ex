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

  @doc """
  `count` keys in increasing order, starting at `time`, a microsecond
  apart and sharing one random clock ID.
  """
  @spec generate(pos_integer(), DateTime.t()) :: [String.t()]
  def generate(count, time \\ DateTime.utc_now()) do
    micros = DateTime.to_unix(time, :microsecond)
    clock_id = :rand.uniform(1024) - 1

    for n <- 0..(count - 1), do: encode(micros + n, clock_id)
  end

  @doc "The key for a microsecond timestamp and a clock ID (0–1023)."
  @spec encode(non_neg_integer(), 0..1023) :: String.t()
  def encode(micros, clock_id) do
    # The top bit is always 0.
    value = (micros &&& 0x1F_FFFF_FFFF_FFFF) <<< 10 ||| clock_id

    for shift <- 60..0//-5, into: "", do: <<Enum.at(@alphabet, value >>> shift &&& 31)>>
  end
end
