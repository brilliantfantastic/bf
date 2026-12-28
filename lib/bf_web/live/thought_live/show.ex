defmodule BrilliantFantasticWeb.ThoughtLive.Show do
  use BrilliantFantasticWeb, :live_view

  import BrilliantFantasticWeb.ThoughtComponents

  alias BrilliantFantastic.Thoughts
  alias BrilliantFantasticWeb.ThoughtLive.GoneError

  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  # A deleted Thought's page answers 410. Raised on a live navigation, the
  # error makes the browser load the page again, which gets the 410 too.
  def handle_params(%{"number" => number}, _uri, socket) do
    case Integer.parse(number) do
      {number, ""} ->
        if Thoughts.deleted?(number), do: raise(GoneError)
        assign_thought(socket, Thoughts.get_by_number(number))

      _ ->
        assign_thought(socket, nil)
    end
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
     |> assign(:chain, Thoughts.chain(thought))
     |> assign(:next, Thoughts.follow_up(thought))
     |> assign(:newer, Thoughts.newer(thought))
     |> assign(:older, Thoughts.older(thought))
     |> assign(:page_title, excerpt(thought))
     |> assign(:page_description, excerpt(thought))
     |> assign(:page_url_path, thought_path(thought))
     |> assign(:page_image, image && BrilliantFantastic.Media.url(image.key))
     |> assign(:page_image_alt, image && image.alt)}
  end

  def render(assigns) do
    ~H"""
    <Layouts.nav_menu />
    <.view_switcher />
    <.by_view>
      <:logbook><.logbook_show thought={@thought} chain={@chain} /></:logbook>
      <:billboard>
        <.billboard_show thought={@thought} next={@next} newer={@newer} older={@older} />
      </:billboard>
      <:pinboard><.pinboard_show thought={@thought} chain={@chain} /></:pinboard>
    </.by_view>
    <.thought_viewer />
    """
  end
end
