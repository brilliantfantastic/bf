defmodule BrilliantFantasticWeb.ThoughtLive.Index do
  use BrilliantFantasticWeb, :live_view

  import BrilliantFantasticWeb.ThoughtComponents

  alias BrilliantFantastic.Thoughts

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:thoughts, Thoughts.list())
     |> assign(:chains, Thoughts.chains())
     |> assign(:look, if(connected?(socket), do: random_look()))
     |> assign(:page_title, "thoughts")
     |> assign(:page_description, "Short thoughts from Jamie Wright, posted here first.")
     |> assign(:page_url_path, "/thoughts")}
  end

  # The fantastic toggle in the nav picks a new look.
  def handle_event("randomize-direction", _params, socket) do
    {:noreply, assign(socket, :look, random_look())}
  end

  def render(assigns) do
    ~H"""
    <Layouts.nav_menu randomize_direction />
    <.by_look look={@look}>
      <:logbook><.logbook_stream chains={@chains} /></:logbook>
      <:billboard><.billboard_stream thoughts={@thoughts} /></:billboard>
      <:pinboard><.pinboard_stream chains={@chains} /></:pinboard>
    </.by_look>
    <.thought_viewer />
    """
  end
end
