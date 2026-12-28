defmodule BrilliantFantasticWeb.ThoughtLive.GoneError do
  @moduledoc """
  Raised for a deleted Thought's page, which answers 410 Gone: the Thought
  was there and won't be back, and its number is never used again.
  """
  defexception message: "thought deleted", plug_status: 410
end
