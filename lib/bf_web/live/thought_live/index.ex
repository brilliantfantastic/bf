defmodule BrilliantFantasticWeb.ThoughtLive.Index do
  use BrilliantFantasticWeb, :live_view

  import BrilliantFantasticWeb.ThoughtComponents

  alias BrilliantFantastic.Thoughts

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign_thoughts()
     |> assign(:page_title, "thoughts")
     |> assign(:page_description, "Short thoughts from Jamie Wright, posted here first.")
     |> assign(:page_url_path, "/thoughts")}
  end

  defp assign_thoughts(socket) do
    thoughts = Thoughts.list()
    socket |> assign(:thoughts, thoughts) |> assign(:chains, Thoughts.chains(thoughts))
  end

  def render(assigns) do
    ~H"""
    <Layouts.nav_menu />
    <.view_switcher />
    <.by_view>
      <:logbook><.logbook_stream chains={@chains} /></:logbook>
      <:billboard><.billboard_stream thoughts={@thoughts} /></:billboard>
      <:pinboard><.pinboard_stream chains={@chains} /></:pinboard>
    </.by_view>
    <.thought_viewer />
    """
  end
end
