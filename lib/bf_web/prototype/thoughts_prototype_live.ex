defmodule BrilliantFantasticWeb.Prototype.ThoughtsLive do
  @moduledoc "PROTOTYPE, throwaway. See BrilliantFantasticWeb.Prototype.Thoughts."
  use BrilliantFantasticWeb, :live_view

  alias BrilliantFantasticWeb.Prototype.{Thoughts, ThoughtsData}

  def mount(_params, _session, socket), do: {:ok, socket}

  def handle_params(params, _uri, socket) do
    thought = params["n"] && ThoughtsData.get(String.to_integer(params["n"]))

    {:noreply,
     socket
     |> assign(:variant, Thoughts.variant(params))
     |> assign(:thought, thought)
     |> assign(:page_title, if(thought, do: Thoughts.excerpt(thought), else: "thoughts"))}
  end

  def render(assigns) do
    ~H"""
    <Layouts.nav_menu />
    <%= if @thought do %>
      <Thoughts.show variant={@variant} t={@thought} />
      <Thoughts.switcher variant={@variant} place={@thought.n} />
    <% else %>
      <Thoughts.index variant={@variant} />
      <Thoughts.switcher variant={@variant} place={:index} />
    <% end %>
    """
  end
end
