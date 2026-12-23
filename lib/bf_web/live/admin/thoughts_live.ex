defmodule BrilliantFantasticWeb.Admin.ThoughtsLive do
  @moduledoc """
  Placeholder for writing thoughts. Requires sign-in.
  """
  use BrilliantFantasticWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :page_title, "admin · thoughts")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        Thoughts
        <:subtitle>Writing thoughts will happen here.</:subtitle>
      </.header>
    </Layouts.app>
    """
  end
end
