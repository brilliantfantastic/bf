defmodule BrilliantFantasticWeb.UserLive.Login do
  use BrilliantFantasticWeb, :live_view

  alias BrilliantFantastic.Accounts
  alias BrilliantFantasticWeb.UserAuth

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-sm space-y-6">
        <.header>
          Sign in
          <:subtitle>We'll email you a link that signs you in.</:subtitle>
        </.header>

        <div :if={local_mail_adapter?()} class="alert alert-info">
          <.icon name="hero-information-circle" class="size-6 shrink-0" />
          <p>
            Dev mail goes to <.link href="/dev/mailbox" class="underline">the mailbox page</.link>.
          </p>
        </div>

        <.form for={@form} id="sign-in-form" phx-submit="submit">
          <.input
            field={@form[:email]}
            type="email"
            label="Email"
            autocomplete="username"
            spellcheck="false"
            required
            phx-mounted={JS.focus()}
          />
          <.button id="sign-in-button" class="btn btn-primary w-full" phx-disable-with="Sending...">
            Email me a link <span aria-hidden="true">→</span>
          </.button>
        </.form>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    if socket.assigns.current_scope do
      {:ok, push_navigate(socket, to: UserAuth.signed_in_path(socket))}
    else
      {:ok, assign(socket, form: to_form(%{"email" => nil}, as: "user"))}
    end
  end

  @impl true
  def handle_event("submit", %{"user" => %{"email" => email}}, socket) do
    :ok = Accounts.deliver_sign_in_link(email, &url(~p"/admin/sign-in/#{&1}"))

    {:noreply,
     socket
     |> put_flash(:info, "Check your email for a sign-in link.")
     |> push_navigate(to: ~p"/admin/sign-in")}
  end

  defp local_mail_adapter? do
    Application.get_env(:bf, BrilliantFantastic.Mailer)[:adapter] == Swoosh.Adapters.Local
  end
end
