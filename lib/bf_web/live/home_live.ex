defmodule BrilliantFantasticWeb.HomeLive do
  use BrilliantFantasticWeb, :live_view

  alias BrilliantFantastic.Blog
  alias BrilliantFantastic.ContactForm
  alias BrilliantFantastic.Photos
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantasticWeb.Components.Illustrations

  import BrilliantFantasticWeb.ThoughtComponents

  require Logger

  @success_headlines [
    "Loud and clear, good buddy!",
    "Bold move, hitting send.",
    "Roger that, space cadet.",
    "Consider us bothered.",
    "Look at you, connecting.",
    "Officially in the void.",
    "Pigeon is en route.",
    "Read you loud and clear.",
    "Well, well, well.",
    "You had us at hello."
  ]

  @success_subtitles [
    "Our fastest carrier pigeon is already stretching its wings.",
    "Way faster than snail mail. Slightly slower than telepathy.",
    "A real human will read this. Wild, right?",
    "We've alerted the pigeons. They seem excited.",
    "No carrier pigeons were harmed in the sending of this message.",
    "Your words are traveling at the speed of internet. So, pretty fast.",
    "We could've used snail mail but we like you too much.",
    "Sit tight. We're composing a reply that's equally fantastic.",
    "The pigeons are arguing over who gets to deliver this one.",
    "Faster than a letter, slower than a hug. We'll be in touch."
  ]

  @directions ~w(
    transformation typography_art generative_canvas world_building
    anti_hero marquee typewriter chromatic tilt fragments
    neon_noir liquid terminal brutalist botanical holographic
    cosmic kaleidoscope
  )

  embed_templates "home_live/**/*"

  def mount(params, _session, socket) do
    direction = if connected?(socket), do: Enum.random(@directions)

    posts = Blog.recent_posts(4)

    socket =
      socket
      |> assign(:page_title, "home")
      |> assign(:page_url_path, "/")
      |> assign(:featured_post, List.first(posts))
      |> assign(:recent_posts, Enum.drop(posts, 1))
      |> assign(:direction, direction)
      |> assign_thoughts()
      |> assign_photos_and_treatment()
      |> assign(:form, to_form(ContactForm.changeset(prefill_contact(params))))
      |> assign(:contact_submitted, false)
      |> assign(:success_headline, Enum.random(@success_headlines))
      |> assign(:success_subtitle, Enum.random(@success_subtitles))

    {:ok, socket}
  end

  def handle_event("randomize-direction", _params, socket) do
    direction = Enum.random(@directions)

    {:noreply,
     socket
     |> assign(:direction, direction)
     |> assign_photos_and_treatment()}
  end

  def handle_event("validate", %{"contact_form" => params}, socket) do
    changeset =
      ContactForm.changeset(params)
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, form: to_form(changeset))}
  end

  def handle_event("submit", %{"contact_form" => params}, socket) do
    changeset = ContactForm.changeset(params)

    case Ecto.Changeset.apply_action(changeset, :submit) do
      {:ok, contact} ->
        deliver_contact_email(contact)

        socket =
          socket
          |> assign(:contact_submitted, true)
          |> assign(:success_headline, Enum.random(@success_headlines))
          |> assign(:success_subtitle, Enum.random(@success_subtitles))
          |> assign(form: to_form(ContactForm.changeset(%{})))

        {:noreply, socket}

      {:error, changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  # Thoughts are only shown where they're enabled (see BrilliantFantastic.Thoughts).
  defp assign_thoughts(socket) do
    if Thoughts.enabled?() do
      thoughts = Thoughts.list()

      socket
      |> assign(:thoughts, Enum.take(thoughts, 6))
      |> assign(:thought_chains, Thoughts.chains(thoughts))
    else
      socket |> assign(:thoughts, []) |> assign(:thought_chains, [])
    end
  end

  # Links elsewhere on the site (e.g. talk pages) send people to /#contact
  # with a `subject` param, so the message arrives already labeled.
  defp prefill_contact(%{"subject" => subject}) when is_binary(subject) do
    %{"subject" => String.slice(subject, 0, 200)}
  end

  defp prefill_contact(_params), do: %{}

  defp assign_photos_and_treatment(socket) do
    direction = socket.assigns[:direction]

    socket
    |> assign(:brilliant_photo, Photos.random(:brilliant))
    |> assign(:fantastic_photo, Photos.random(:fantastic))
    |> assign(:fantastic_treatment_class, treatment_group_for(direction))
  end

  def treatment_group_for(nil), do: nil

  def treatment_group_for(direction) do
    case direction do
      d when d in ~w(neon_noir terminal chromatic) ->
        "treatment-scanline"

      d when d in ~w(holographic cosmic kaleidoscope generative_canvas) ->
        "treatment-soft-glow"

      d when d in ~w(brutalist typography_art fragments transformation anti_hero) ->
        "treatment-structural"

      d when d in ~w(botanical liquid world_building) ->
        "treatment-organic"

      _ ->
        "treatment-restrained"
    end
  end

  defp deliver_contact_email(contact) do
    Task.start(fn ->
      case BrilliantFantastic.ContactNotifier.deliver_contact_message(contact) do
        {:ok, _} -> :ok
        {:error, reason} -> Logger.error("Contact form email failed: #{inspect(reason)}")
      end
    end)
  end
end
