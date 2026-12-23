defmodule BrilliantFantasticWeb.UserLive.Confirmation do
  @moduledoc """
  The page a magic link opens. Signing in takes a button press, so an email
  client that fetches the link ahead of time doesn't use it up.
  """
  use BrilliantFantasticWeb, :live_view

  alias BrilliantFantastic.Accounts

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-sm space-y-6">
        <.header>
          Sign in
          <:subtitle>as {@user.email}</:subtitle>
        </.header>

        <.form
          for={@form}
          id="confirm-sign-in-form"
          phx-submit="submit"
          phx-mounted={JS.focus_first()}
          action={~p"/admin/sign-in"}
          phx-trigger-action={@trigger_submit}
        >
          <input type="hidden" name={@form[:token].name} value={@form[:token].value} />
          <.button
            id="confirm-sign-in-button"
            phx-disable-with="Signing in..."
            class="btn btn-primary w-full"
          >
            Sign in <span aria-hidden="true">→</span>
          </.button>
        </.form>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"token" => token}, _session, socket) do
    if user = Accounts.get_user_by_magic_link_token(token) do
      form = to_form(%{"token" => token}, as: "user")

      {:ok, assign(socket, user: user, form: form, trigger_submit: false),
       temporary_assigns: [form: nil]}
    else
      {:ok,
       socket
       |> put_flash(:error, "That link is invalid or has expired.")
       |> push_navigate(to: ~p"/admin/sign-in")}
    end
  end

  @impl true
  def handle_event("submit", %{"user" => params}, socket) do
    {:noreply, assign(socket, form: to_form(params, as: "user"), trigger_submit: true)}
  end
end
