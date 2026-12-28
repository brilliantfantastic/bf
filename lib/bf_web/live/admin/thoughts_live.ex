defmodule BrilliantFantasticWeb.Admin.ThoughtsLive do
  @moduledoc """
  The admin home for Thoughts, linking to the composer. Requires sign-in.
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
        <:subtitle>Write one, review it, and send it out.</:subtitle>
        <:actions>
          <.link id="new-thought" navigate={~p"/admin/thoughts/new"} class="btn btn-primary">
            <.icon name="hero-pencil-square" class="size-4" /> New Thought
          </.link>
        </:actions>
      </.header>
    </Layouts.app>
    """
  end
end
