defmodule BrilliantFantasticWeb.Admin.ConnectionsLive do
  @moduledoc """
  The Bluesky and LinkedIn connections that Echoes are sent through: each
  one's status, with Connect or Reconnect. Requires sign-in.

  Bluesky connects here, with the app password from config. LinkedIn
  connects through its OAuth flow, in `BrilliantFantasticWeb.Connections.LinkedInController`.
  """
  use BrilliantFantasticWeb, :live_view

  alias BrilliantFantastic.Connections

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "admin · connections")
     |> load_connections()}
  end

  @impl true
  def handle_event("connect_bluesky", _params, socket) do
    socket =
      case Connections.connect_bluesky() do
        {:ok, connection} ->
          put_flash(socket, :info, "Bluesky connected as @#{connection.account_name}.")

        {:error, :not_configured} ->
          put_flash(socket, :error, "Set Bluesky environment variables first.")

        {:error, :unauthorized} ->
          put_flash(socket, :error, "Bluesky refused the app password.")

        {:error, _reason} ->
          put_flash(socket, :error, "Bluesky didn't answer. Try again.")
      end

    {:noreply, load_connections(socket)}
  end

  def handle_event("disconnect", %{"platform" => platform}, socket) do
    {platform, name} =
      case platform do
        "bluesky" -> {:bluesky, "Bluesky"}
        "linkedin" -> {:linkedin, "LinkedIn"}
      end

    :ok = Connections.disconnect(platform)

    {:noreply,
     socket
     |> put_flash(:info, "#{name} disconnected.")
     |> load_connections()}
  end

  defp load_connections(socket) do
    assign(socket,
      now: DateTime.utc_now(),
      bluesky: Connections.get_connection(:bluesky),
      linkedin: Connections.get_connection(:linkedin),
      bluesky_configured?: Connections.configured?(:bluesky),
      linkedin_configured?: Connections.configured?(:linkedin)
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        Connections
        <:subtitle>Where Echoes are sent.</:subtitle>
      </.header>

      <ul class="divide-y divide-base-300 rounded-box border border-base-300">
        <.connection
          id="bluesky-connection"
          platform="bluesky"
          name="Bluesky"
          connection={@bluesky}
          now={@now}
          configured?={@bluesky_configured?}
        >
          <:account :let={connection}>@{connection.account_name}</:account>
          <:action :let={label}>
            <button
              id="connect-bluesky"
              type="button"
              phx-click="connect_bluesky"
              phx-disable-with="Connecting…"
              class="btn btn-sm btn-primary"
            >
              {label}
            </button>
          </:action>
        </.connection>

        <.connection
          id="linkedin-connection"
          platform="linkedin"
          name="LinkedIn"
          connection={@linkedin}
          now={@now}
          configured?={@linkedin_configured?}
        >
          <:account :let={connection}>{connection.account_name}</:account>
          <:action :let={label}>
            <.link
              id="connect-linkedin"
              href={~p"/admin/connections/linkedin"}
              class="btn btn-sm btn-primary"
            >
              {label}
            </.link>
          </:action>
        </.connection>
      </ul>
    </Layouts.app>
    """
  end

  attr :id, :string, required: true
  attr :platform, :string, required: true
  attr :name, :string, required: true
  attr :connection, :any, required: true
  attr :now, DateTime, required: true
  attr :configured?, :boolean, required: true
  slot :account, required: true
  slot :action, required: true

  defp connection(assigns) do
    assigns =
      assign(assigns,
        reconnect?: Connections.reconnect_needed?(assigns.connection, assigns.now),
        days: assigns.connection && Connections.days_until_expiry(assigns.connection, assigns.now)
      )

    ~H"""
    <li id={@id} class="flex items-center gap-4 p-4">
      <span
        class={["size-2.5 shrink-0 rounded-full", dot_color(@reconnect?, @days)]}
        aria-hidden="true"
      />
      <div class="min-w-0 flex-1">
        <p class="font-semibold">{@name}</p>
        <p class="text-sm text-base-content/70" data-role="status">
          <%= cond do %>
            <% is_nil(@connection) -> %>
              Not connected.
            <% @reconnect? -> %>
              Expired. Reconnect to keep sending Echoes.
            <% true -> %>
              Connected as {render_slot(@account, @connection)}.
          <% end %>
        </p>
        <p :if={!@configured? && @reconnect?} class="text-sm text-base-content/70" data-role="setup">
          Set {@name} environment variables to connect.
        </p>
        <p :if={@days && !@reconnect?} class="text-sm text-base-content/70" data-role="expiry">
          {@name} expires {expiry(@days)}.
        </p>
      </div>
      <div class="flex flex-none items-center gap-2">
        <button
          :if={@connection}
          id={"disconnect-#{@platform}"}
          type="button"
          phx-click="disconnect"
          phx-value-platform={@platform}
          data-confirm={"Disconnect #{@name}? Echoes won't go there until you connect again."}
          class="btn btn-sm btn-ghost"
        >
          Disconnect
        </button>
        <%= if @configured? do %>
          {render_slot(@action, if(@connection, do: "Reconnect", else: "Connect"))}
        <% end %>
      </div>
    </li>
    """
  end

  # Grey when it needs connecting, amber in the last week before it expires.
  defp dot_color(true, _days), do: "bg-base-300"
  defp dot_color(false, days) when is_integer(days) and days <= 7, do: "bg-warning"
  defp dot_color(false, _days), do: "bg-success"

  defp expiry(0), do: "today"
  defp expiry(1), do: "in 1 day"
  defp expiry(days), do: "in #{days} days"
end
