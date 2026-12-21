defmodule BrilliantFantasticWeb.ThoughtLive.Show do
  use BrilliantFantasticWeb, :live_view

  import BrilliantFantasticWeb.ThoughtComponents

  alias BrilliantFantastic.Thoughts

  def mount(_params, _session, socket) do
    {:ok, assign(socket, :look, if(connected?(socket), do: random_look()))}
  end

  def handle_params(%{"number" => number}, _uri, socket) do
    case Integer.parse(number) do
      {number, ""} -> assign_thought(socket, Thoughts.get(number))
      _ -> assign_thought(socket, nil)
    end
  end

  # The fantastic toggle in the nav picks a new look.
  def handle_event("randomize-direction", _params, socket) do
    {:noreply, assign(socket, :look, random_look())}
  end

  defp assign_thought(socket, nil) do
    {:noreply,
     socket
     |> put_flash(:error, "Thought not found")
     |> push_navigate(to: ~p"/thoughts")}
  end

  defp assign_thought(socket, thought) do
    image = List.first(thought.images)

    {:noreply,
     socket
     |> assign(:thought, thought)
     |> assign(:page_title, excerpt(thought))
     |> assign(:page_description, excerpt(thought))
     |> assign(:page_url_path, thought_path(thought))
     |> assign(:page_image, image && image.src)
     |> assign(:page_image_alt, image && image.alt)}
  end

  def render(assigns) do
    ~H"""
    <Layouts.nav_menu randomize_direction />
    <.by_look look={@look}>
      <:logbook><.logbook_show thought={@thought} /></:logbook>
      <:billboard><.billboard_show thought={@thought} /></:billboard>
      <:pinboard><.pinboard_show thought={@thought} /></:pinboard>
    </.by_look>
    <.thought_viewer />
    """
  end
end
