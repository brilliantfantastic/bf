defmodule BrilliantFantasticWeb.Admin.ThoughtComposerLive do
  @moduledoc """
  Where an admin writes a Thought and publishes it. Requires sign-in.

  Two steps on one page, made for a phone:

    * **Compose:** the text, the Bluesky and LinkedIn switches, and the
      Bluesky thread split, shown as the text is written. The last link
      gets a card, fetched in the background, which the admin can remove.
    * **Review:** exactly what each platform gets and the site page.
      Confirm publishes it (see `BrilliantFantastic.Thoughts.publish/2`).

  Bluesky posts show their links, hashtags and mentions as Bluesky will.
  Mentions are looked up in the background when the admin reviews, so a
  handle that doesn't exist stays plain, as it will on Bluesky.

  The switches start as they were on the last Thought. A platform whose
  connection needs renewing is off, with a link to reconnect it.
  """
  use BrilliantFantasticWeb, :live_view

  import BrilliantFantasticWeb.ThoughtComponents, only: [logbook_show: 1]

  alias BrilliantFantastic.{Connections, Media, Thoughts}
  alias BrilliantFantastic.Thoughts.{LinkCard, LinkPreview, Text, Thought}

  @names %{"bluesky" => "Bluesky", "linkedin" => "LinkedIn"}

  @impl true
  def mount(_params, _session, socket) do
    connections = Map.new(Thoughts.platforms(), &{&1, connection(&1)})
    connected = for {platform, %{reconnect?: false}} <- connections, do: platform
    on = (Thoughts.last_platforms() || Thoughts.platforms()) |> Enum.filter(&(&1 in connected))

    {:ok,
     socket
     |> assign(
       page_title: "admin · new thought",
       step: :compose,
       connections: connections,
       on: MapSet.new(on),
       card: nil,
       card_url: nil,
       card_loading?: false,
       dismissed: MapSet.new(),
       # Handle => DID, or nil for no such account. Filled in on review.
       handles: %{}
     )
     |> put_body("")}
  end

  defp connection(platform) do
    connection = Connections.get_connection(String.to_existing_atom(platform))

    %{
      reconnect?: Connections.reconnect_needed?(connection),
      account: connection && connection.account_name
    }
  end

  ## Events

  @impl true
  def handle_event("change", %{"thought" => %{"body" => body}}, socket) do
    {:noreply, socket |> put_body(body) |> maybe_fetch_card()}
  end

  def handle_event("toggle", %{"platform" => platform}, socket) do
    on =
      cond do
        platform in socket.assigns.on ->
          MapSet.delete(socket.assigns.on, platform)

        socket.assigns.connections[platform][:reconnect?] == false ->
          MapSet.put(socket.assigns.on, platform)

        true ->
          socket.assigns.on
      end

    {:noreply, socket |> assign(:on, on) |> put_previews()}
  end

  def handle_event("remove_card", _params, socket) do
    {:noreply,
     socket
     |> assign(
       card: nil,
       card_loading?: false,
       dismissed: MapSet.put(socket.assigns.dismissed, socket.assigns.card_url)
     )
     |> put_previews()}
  end

  def handle_event("review", _params, socket) do
    if socket.assigns.ready? do
      number = Thoughts.next_number()

      {:noreply,
       socket
       |> assign(
         step: :review,
         number: number,
         thought: preview_thought(socket.assigns, number)
       )
       |> resolve_handles()}
    else
      {:noreply, socket}
    end
  end

  def handle_event("back", _params, socket) do
    {:noreply, assign(socket, :step, :compose)}
  end

  def handle_event("confirm", _params, socket) do
    attrs = %{body: socket.assigns.body, link_card: card_attrs(socket.assigns.card)}

    case socket.assigns.ready? && Thoughts.publish(attrs, MapSet.to_list(socket.assigns.on)) do
      {:ok, thought} ->
        {:noreply,
         socket
         |> put_flash(:info, "Thought #{thought.number} is live.")
         |> push_navigate(to: ~p"/admin/thoughts")}

      _not_published ->
        {:noreply,
         socket
         |> assign(:step, :compose)
         |> put_flash(:error, "The Thought couldn't be published. Check it and try again.")}
    end
  end

  @impl true
  def handle_async(:card, {:ok, {url, result}}, socket) do
    if url == socket.assigns.card_url do
      card =
        case result do
          {:ok, card} -> card
          {:error, _reason} -> nil
        end

      {:noreply, socket |> assign(card: card, card_loading?: false) |> put_previews()}
    else
      {:noreply, socket}
    end
  end

  def handle_async(:card, {:exit, _reason}, socket) do
    {:noreply, assign(socket, :card_loading?, false)}
  end

  def handle_async(:handles, {:ok, resolved}, socket) do
    {:noreply, assign(socket, :handles, Map.merge(socket.assigns.handles, resolved))}
  end

  def handle_async(:handles, {:exit, _reason}, socket), do: {:noreply, socket}

  ## State

  defp put_body(socket, body) do
    socket
    |> assign(body: body, form: to_form(%{"body" => body}, as: :thought))
    |> put_previews()
  end

  # The card follows the last link. A new link starts a fetch; a link the admin
  # removed the card for stays without one.
  defp maybe_fetch_card(socket) do
    url = Text.card_link(socket.assigns.body)

    cond do
      url == socket.assigns.card_url ->
        socket

      is_nil(url) or url in socket.assigns.dismissed ->
        socket |> assign(card: nil, card_url: url, card_loading?: false) |> put_previews()

      true ->
        socket
        |> assign(card: nil, card_url: url, card_loading?: true)
        |> put_previews()
        |> start_async(:card, fn -> {url, LinkPreview.card(url)} end)
    end
  end

  defp put_previews(socket) do
    %{body: body, card: card} = socket.assigns
    card_url = card && card.url
    linkedin = Text.LinkedIn.post(body, card_url)

    linkedin_over? = String.length(linkedin) > Text.LinkedIn.limit()

    assign(socket,
      thread: Text.Bluesky.thread(body, card_url),
      linkedin: linkedin,
      linkedin_over?: linkedin_over?,
      # Something to say, and short enough for every platform switched on.
      ready?: String.trim(body) != "" and not ("linkedin" in socket.assigns.on and linkedin_over?)
    )
  end

  # Looks up the handles the thread mentions that haven't been looked up
  # yet. A failed lookup shows the mention plain and is tried again on the
  # next review.
  defp resolve_handles(socket) do
    handles =
      socket.assigns.thread
      |> Enum.flat_map(&Text.Bluesky.handles/1)
      |> Enum.uniq()
      |> Enum.reject(&Map.has_key?(socket.assigns.handles, &1))

    if "bluesky" in socket.assigns.on and handles != [] do
      start_async(socket, :handles, fn -> lookup_handles(handles) end)
    else
      socket
    end
  end

  # Each handle's DID, or nil for no such account, looked up at once. A
  # handle whose lookup failed is left out.
  defp lookup_handles(handles) do
    handles
    |> Task.async_stream(&{&1, Connections.resolve_bluesky_handle(&1)},
      timeout: :infinity,
      ordered: false
    )
    |> Enum.flat_map(fn
      {:ok, {handle, {:ok, did}}} -> [{handle, did}]
      _failed -> []
    end)
    |> Map.new()
  end

  defp card_attrs(nil), do: nil
  defp card_attrs(card), do: Map.take(card, [:url, :title, :description, :image_key])

  # The Thought as the site will show it, for the review step.
  defp preview_thought(assigns, number) do
    %Thought{
      number: number,
      body: assigns.body,
      published_at: DateTime.utc_now(:second),
      link_card: assigns.card && struct(LinkCard, card_attrs(assigns.card)),
      images: [],
      echoes: [],
      follows: nil
    }
  end

  ## Rendering

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div :if={@step == :compose} id="composer" class="space-y-6 pb-28">
        <.header>
          New Thought
          <:subtitle>Written once, echoed where it's switched on.</:subtitle>
        </.header>

        <div id="composer-ticket" class="composer-ticket">
          <section id="thought-sheet" class="composer-sheet space-y-4">
            <.form for={@form} id="thought-form" phx-change="change" phx-submit="review">
              <label for="thought-body" class="sr-only">Thought</label>
              <textarea
                id="thought-body"
                name={@form[:body].name}
                rows="7"
                phx-debounce="400"
                placeholder="What's on your mind?"
                class="w-full resize-y rounded-field border border-base-300 bg-base-100 p-4 text-lg leading-relaxed transition focus:border-primary focus:outline-none focus:ring-2 focus:ring-primary/20"
              >{Phoenix.HTML.Form.normalize_value("textarea", @form[:body].value)}</textarea>
              <p class="mt-1 text-xs text-base-content/60">
                A line with only <code>---</code> starts a new Bluesky post.
              </p>
            </.form>

            <div id="link-card-slot">
              <div
                :if={@card_loading?}
                id="link-card-loading"
                class="flex animate-pulse items-center gap-3 rounded-box border border-base-300 p-3 text-sm text-base-content/60"
              >
                <.icon name="hero-link" class="size-4" />
                Fetching a preview of {Text.site(@card_url)}…
              </div>
              <div :if={@card} id="link-card" class="relative">
                <.card card={@card} />
                <button
                  id="remove-card"
                  type="button"
                  phx-click="remove_card"
                  class="btn btn-circle btn-xs absolute top-2 right-2 shadow"
                  aria-label="Remove the link card"
                >
                  <.icon name="hero-x-mark" class="size-4" />
                </button>
              </div>
            </div>
          </section>

          <div class="composer-tear" aria-hidden="true">
            <.fastener id="fastener-left" class="composer-fastener left-3" />
            <.fastener id="fastener-right" class="composer-fastener right-3" />
          </div>

          <fieldset id="platforms" class="composer-stub space-y-3">
            <legend class="sr-only">Echo to</legend>
            <p class="text-sm font-semibold">Echoes</p>
            <.switch
              :for={platform <- Thoughts.platforms()}
              platform={platform}
              on={platform in @on}
              reconnect?={@connections[platform].reconnect?}
              note={note(platform, assigns)}
              preview?={platform == "bluesky" and @thread != []}
            >
              <ol
                :if={platform == "bluesky"}
                id="bluesky-split"
                class="bsky-thread"
              >
                <li :for={{post, index} <- Enum.with_index(@thread, 1)} id={"bluesky-split-#{index}"}>
                  <p class="whitespace-pre-wrap text-sm" phx-no-format><.bluesky_text text={post} handles={@handles} /></p>
                  <p
                    :if={@card && index == card_post(@thread, @card)}
                    id="bluesky-split-card"
                    class="mt-2 flex items-center gap-1.5 text-xs text-base-content/60"
                  >
                    <.icon name="hero-photo" class="size-3.5" /> Link card · {Text.site(@card.url)}
                  </p>
                  <span class="mt-1 block text-right text-xs text-base-content/50">
                    {String.length(post)}/{Text.Bluesky.limit()}
                  </span>
                </li>
              </ol>
            </.switch>
          </fieldset>
        </div>

        <div class="fixed inset-x-0 bottom-0 z-30 border-t border-base-300 bg-base-100/90 px-4 py-3 backdrop-blur">
          <div class="mx-auto flex max-w-2xl items-center justify-end gap-3">
            <p :if={"linkedin" in @on and @linkedin_over?} class="text-sm text-error">
              Too long for LinkedIn.
            </p>
            <button
              id="review-button"
              type="submit"
              form="thought-form"
              disabled={not @ready?}
              class="btn btn-primary"
            >
              Review <.icon name="hero-arrow-right" class="size-4" />
            </button>
          </div>
        </div>
      </div>

      <div :if={@step == :review} id="review" class="space-y-8 pb-28">
        <.header>
          Review Thought {@number}
          <:subtitle>Exactly what goes out. Publish sends it; there's no undo.</:subtitle>
        </.header>

        <.review_section :if={"bluesky" in @on} id="review-bluesky" platform="bluesky">
          <:title>Bluesky</:title>
          <ol class="space-y-0 overflow-hidden rounded-box border border-base-300">
            <li
              :for={{post, index} <- Enum.with_index(@thread, 1)}
              id={"review-bluesky-#{index}"}
              class="border-base-300 p-4 not-last:border-b"
            >
              <p class="mb-1 text-sm">
                <span class="font-semibold">@{@connections["bluesky"].account}</span>
                <span class="text-base-content/50">· {index}/{length(@thread)}</span>
              </p>
              <p class="whitespace-pre-wrap"><.bluesky_text text={post} handles={@handles} /></p>
              <div :if={@card && index == card_post(@thread, @card)} class="mt-3">
                <.card card={@card} />
              </div>
            </li>
          </ol>
        </.review_section>

        <.review_section :if={"linkedin" in @on} id="review-linkedin" platform="linkedin">
          <:title>LinkedIn</:title>
          <div class="rounded-box border border-base-300 p-4">
            <p class="mb-2 text-sm font-semibold">{@connections["linkedin"].account}</p>
            <p class="whitespace-pre-wrap">{@linkedin}</p>
            <div :if={@card} class="mt-3"><.card card={@card} /></div>
          </div>
        </.review_section>

        <.review_section id="review-site" platform="site">
          <:title>bf.lol/thoughts/{@number}</:title>
          <div class="composer-site-preview overflow-hidden rounded-box border border-base-300">
            <.logbook_show thought={@thought} chain={[@thought]} />
          </div>
        </.review_section>

        <div class="fixed inset-x-0 bottom-0 z-30 border-t border-base-300 bg-base-100/90 px-4 py-3 backdrop-blur">
          <div class="mx-auto flex max-w-2xl items-center justify-between gap-3">
            <button id="back-button" type="button" phx-click="back" class="btn btn-ghost">
              <.icon name="hero-arrow-left" class="size-4" /> Edit
            </button>
            <button
              id="confirm-button"
              type="button"
              phx-click="confirm"
              phx-disable-with="Publishing…"
              class="btn btn-primary"
            >
              Publish
            </button>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp note("linkedin", %{linkedin: linkedin}),
    do: "#{format_count(String.length(linkedin))}/#{format_count(Text.LinkedIn.limit())}"

  defp note("bluesky", %{thread: []}), do: "Split at #{Text.Bluesky.limit()} characters"
  defp note("bluesky", %{thread: [_]}), do: "One post"
  defp note("bluesky", %{thread: thread}), do: "A thread of #{length(thread)} posts"

  defp format_count(n) when n >= 1000,
    do: "#{div(n, 1000)},#{n |> rem(1000) |> Integer.to_string() |> String.pad_leading(3, "0")}"

  defp format_count(n), do: Integer.to_string(n)

  attr :platform, :string, required: true
  attr :on, :boolean, required: true
  attr :reconnect?, :boolean, required: true
  attr :note, :string, required: true
  attr :preview?, :boolean, default: false
  slot :inner_block, doc: "what the platform gets, shown while it's on and there's a preview"

  defp switch(assigns) do
    assigns = assign(assigns, :name, @names[assigns.platform])

    ~H"""
    <div
      id={"platform-#{@platform}"}
      class={[
        "rounded-box border bg-base-100 transition-colors",
        if(@on, do: "border-base-300", else: "border-base-300/60")
      ]}
    >
      <div class="flex items-center gap-3 px-4 py-3">
        <div class="min-w-0 flex-1">
          <p class="flex items-center gap-2 font-medium">
            <.platform_logo platform={@platform} />{@name}
          </p>
          <p class="text-xs text-base-content/60">
            <%= if @reconnect? do %>
              Not connected.
            <% else %>
              {@note}
            <% end %>
          </p>
        </div>
        <.link
          :if={@reconnect?}
          id={"reconnect-#{@platform}"}
          navigate={~p"/admin/connections"}
          class="btn btn-sm btn-outline"
        >
          Reconnect
        </.link>
        <button
          id={"toggle-#{@platform}"}
          type="button"
          role="switch"
          aria-checked={to_string(@on)}
          aria-label={"Echo to #{@name}"}
          disabled={@reconnect?}
          phx-click="toggle"
          phx-value-platform={@platform}
          class={[
            "relative inline-flex h-7 w-12 flex-none items-center rounded-full transition-colors duration-200 disabled:cursor-not-allowed disabled:opacity-40",
            if(@on, do: "bg-primary", else: "bg-base-300")
          ]}
        >
          <span class={[
            "inline-block size-5 rounded-full bg-white shadow transition-transform duration-200",
            if(@on, do: "translate-x-6", else: "translate-x-1")
          ]} />
        </button>
      </div>
      <div :if={@on and @preview?} class="border-t border-base-300 px-4 py-3">
        {render_slot(@inner_block)}
      </div>
    </div>
    """
  end

  # The Bluesky post the card goes with, counting from 1, as it's sent.
  defp card_post(thread, card), do: Text.Bluesky.card_index(thread, card.url) + 1

  attr :card, :map, required: true

  defp card(assigns) do
    assigns = assign(assigns, :image, Media.url(assigns.card.image_key) || assigns.card.image_url)

    ~H"""
    <div class="overflow-hidden rounded-box border border-base-300 bg-base-100">
      <img :if={@image} src={@image} alt="" class="aspect-[1.91/1] w-full object-cover" />
      <div class="space-y-0.5 p-3">
        <p class="font-semibold leading-snug">{@card.title}</p>
        <p :if={@card.description != ""} class="line-clamp-2 text-sm text-base-content/70">
          {@card.description}
        </p>
        <p class="flex items-center gap-1 text-xs text-base-content/60">
          <.icon name="hero-globe-alt" class="size-3.5" /> {Text.site(@card.url)}
        </p>
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :class, :string, default: nil

  # A brass paper fastener: a domed head, its two legs spread out where
  # they were pressed through. It pins the Echoes to the Thought.
  defp fastener(assigns) do
    ~H"""
    <svg id={@id} viewBox="0 0 32 32" class={@class}>
      <defs>
        <linearGradient id={"#{@id}-leg"} x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stop-color="#e9c46a" />
          <stop offset="1" stop-color="#a8761f" />
        </linearGradient>
        <radialGradient id={"#{@id}-head"} cx="0.35" cy="0.3" r="0.75">
          <stop offset="0" stop-color="#fff6d5" />
          <stop offset="0.35" stop-color="#e8bf57" />
          <stop offset="0.8" stop-color="#b07d22" />
          <stop offset="1" stop-color="#7c5414" />
        </radialGradient>
      </defs>
      <path d="M14.5 15 L5 29.5 L8 30.5 L17 17 Z" fill={"url(##{@id}-leg)"} />
      <path d="M17.5 15 L27 29.5 L24 30.5 L15 17 Z" fill={"url(##{@id}-leg)"} />
      <circle cx="16" cy="13" r="9" fill={"url(##{@id}-head)"} stroke="#6f4a10" stroke-width="0.6" />
      <ellipse cx="13" cy="9.5" rx="3.2" ry="1.8" fill="#fffbe9" opacity="0.55" />
    </svg>
    """
  end

  attr :id, :string, required: true
  attr :platform, :string, required: true
  attr :rest, :global
  slot :title, required: true
  slot :inner_block, required: true

  # One place in the review, under a header with its logo that folds it
  # away and back. Open to start with; the fold stays put across updates.
  defp review_section(assigns) do
    ~H"""
    <section id={@id} class="space-y-2" {@rest}>
      <h2>
        <button
          id={"#{@id}-toggle"}
          type="button"
          aria-expanded="true"
          aria-controls={"#{@id}-body"}
          phx-click={
            JS.toggle(to: "##{@id}-body")
            |> JS.toggle_class("-rotate-90", to: "##{@id}-chevron")
            |> JS.toggle_attribute({"aria-expanded", "true", "false"})
          }
          class="group -mx-2 flex w-[calc(100%+1rem)] cursor-pointer items-center gap-2 rounded-field px-2 py-1.5 text-sm font-semibold transition-colors hover:bg-base-200"
        >
          <.platform_logo platform={@platform} />
          <span>{render_slot(@title)}</span>
          <span
            id={"#{@id}-chevron"}
            class="ml-auto flex text-base-content/50 transition-transform duration-200 group-hover:text-base-content"
          >
            <.icon name="hero-chevron-down" class="size-4" />
          </span>
        </button>
      </h2>
      <div id={"#{@id}-body"}>{render_slot(@inner_block)}</div>
    </section>
    """
  end

  attr :platform, :string, required: true

  defp platform_logo(%{platform: "bluesky"} = assigns) do
    ~H"""
    <svg viewBox="0 0 600 530" class="size-4 shrink-0" aria-hidden="true">
      <path
        fill="#1185fe"
        d="m135.72 44.03c66.496 49.921 138.02 151.14 164.28 205.46 26.262-54.316 97.782-155.54 164.28-205.46 47.98-36.021 125.72-63.892 125.72 24.795 0 17.712-10.155 148.79-16.111 170.07-20.703 73.984-96.144 92.854-163.25 81.433 117.3 19.964 147.14 86.092 82.697 152.22-122.39 125.59-175.91-31.511-189.63-71.766-2.514-7.3797-3.6904-10.832-3.7077-7.8964-0.0174-2.9357-1.1937 0.51669-3.7077 7.8964-13.714 40.255-67.233 197.36-189.63 71.766-64.444-66.128-34.605-132.26 82.697-152.22-67.108 11.421-142.55-7.4491-163.25-81.433-5.9562-21.282-16.111-152.36-16.111-170.07 0-88.687 77.742-60.816 125.72-24.795z"
      />
    </svg>
    """
  end

  defp platform_logo(%{platform: "linkedin"} = assigns) do
    ~H"""
    <svg viewBox="0 0 24 24" class="size-4 shrink-0" aria-hidden="true">
      <path
        fill="#0a66c2"
        d="M20.447 20.452h-3.554v-5.569c0-1.328-.027-3.037-1.852-3.037-1.853 0-2.136 1.445-2.136 2.939v5.667H9.351V9h3.414v1.561h.046c.477-.9 1.637-1.85 3.37-1.85 3.601 0 4.267 2.37 4.267 5.455v6.286zM5.337 7.433c-1.144 0-2.063-.926-2.063-2.065 0-1.138.92-2.063 2.063-2.063 1.14 0 2.064.925 2.064 2.063 0 1.139-.925 2.065-2.064 2.065zm1.782 13.019H3.555V9h3.564v11.452zM22.225 0H1.771C.792 0 0 .774 0 1.729v20.542C0 23.227.792 24 1.771 24h20.451C23.2 24 24 23.227 24 22.271V1.729C24 .774 23.2 0 22.222 0h.003z"
      />
    </svg>
    """
  end

  # The site's own logo, in the text color.
  defp platform_logo(%{platform: "site"} = assigns) do
    ~H"""
    <svg viewBox="0 0 71 48" fill="currentColor" class="h-4 w-6 shrink-0" aria-hidden="true">
      <path d="m26.371 33.477-.552-.1c-3.92-.729-6.397-3.1-7.57-6.829-.733-2.324.597-4.035 3.035-4.148 1.995-.092 3.362 1.055 4.57 2.39 1.557 1.72 2.984 3.558 4.514 5.305 2.202 2.515 4.797 4.134 8.347 3.634 3.183-.448 5.958-1.725 8.371-3.828.363-.316.761-.592 1.144-.886l-.241-.284c-2.027.63-4.093.841-6.205.735-3.195-.16-6.24-.828-8.964-2.582-2.486-1.601-4.319-3.746-5.19-6.611-.704-2.315.736-3.934 3.135-3.6.948.133 1.746.56 2.463 1.165.583.493 1.143 1.015 1.738 1.493 2.8 2.25 6.712 2.375 10.265-.068-5.842-.026-9.817-3.24-13.308-7.313-1.366-1.594-2.7-3.216-4.095-4.785-2.698-3.036-5.692-5.71-9.79-6.623C12.8-.623 7.745.14 2.893 2.361 1.926 2.804.997 3.319 0 4.149c.494 0 .763.006 1.032 0 2.446-.064 4.28 1.023 5.602 3.024.962 1.457 1.415 3.104 1.761 4.798.513 2.515.247 5.078.544 7.605.761 6.494 4.08 11.026 10.26 13.346 2.267.852 4.591 1.135 7.172.555ZM10.751 3.852c-.976.246-1.756-.148-2.56-.962 1.377-.343 2.592-.476 3.897-.528-.107.848-.607 1.306-1.336 1.49Zm32.002 37.924c-.085-.626-.62-.901-1.04-1.228-1.857-1.446-4.03-1.958-6.333-2-1.375-.026-2.735-.128-4.031-.61-.595-.22-1.26-.505-1.244-1.272.015-.78.693-1 1.31-1.184.505-.15 1.026-.247 1.6-.382-1.46-.936-2.886-1.065-4.787-.3-2.993 1.202-5.943 1.06-8.926-.017-1.684-.608-3.179-1.563-4.735-2.408l-.077.057c1.29 2.115 3.034 3.817 5.004 5.271 3.793 2.8 7.936 4.471 12.784 3.73A66.714 66.714 0 0 1 37 40.877c1.98-.16 3.866.398 5.753.899Zm-9.14-30.345c-.105-.076-.206-.266-.42-.069 1.745 2.36 3.985 4.098 6.683 5.193 4.354 1.767 8.773 2.07 13.293.51 3.51-1.21 6.033-.028 7.343 3.38.19-3.955-2.137-6.837-5.843-7.401-2.084-.318-4.01.373-5.962.94-5.434 1.575-10.485.798-15.094-2.553Zm27.085 15.425c.708.059 1.416.123 2.124.185-1.6-1.405-3.55-1.517-5.523-1.404-3.003.17-5.167 1.903-7.14 3.972-1.739 1.824-3.31 3.87-5.903 4.604.043.078.054.117.066.117.35.005.699.021 1.047.005 3.768-.17 7.317-.965 10.14-3.7.89-.86 1.685-1.817 2.544-2.71.716-.746 1.584-1.159 2.645-1.07Zm-8.753-4.67c-2.812.246-5.254 1.409-7.548 2.943-1.766 1.18-3.654 1.738-5.776 1.37-.374-.066-.75-.114-1.124-.17l-.013.156c.135.07.265.151.405.207.354.14.702.308 1.07.395 4.083.971 7.992.474 11.516-1.803 2.221-1.435 4.521-1.707 7.013-1.336.252.038.503.083.756.107.234.022.479.255.795.003-2.179-1.574-4.526-2.096-7.094-1.872Zm-10.049-9.544c1.475.051 2.943-.142 4.486-1.059-.452.04-.643.04-.827.076-2.126.424-4.033-.04-5.733-1.383-.623-.493-1.257-.974-1.889-1.457-2.503-1.914-5.374-2.555-8.514-2.5.05.154.054.26.108.315 3.417 3.455 7.371 5.836 12.369 6.008Zm24.727 17.731c-2.114-2.097-4.952-2.367-7.578-.537 1.738.078 3.043.632 4.101 1.728a13 13 0 0 0 1.182 1.106c1.6 1.29 4.311 1.352 5.896.155-1.861-.726-1.861-.726-3.601-2.452Zm-21.058 16.06c-1.858-3.46-4.981-4.24-8.59-4.008a9.667 9.667 0 0 1 2.977 1.39c.84.586 1.547 1.311 2.243 2.055 1.38 1.473 3.534 2.376 4.962 2.07-.656-.412-1.238-.848-1.592-1.507Zl-.006.006-.036-.004.021.018.012.053Za.127.127 0 0 0 .015.043c.005.008.038 0 .058-.002Zl-.008.01.005.026.024.014Z" />
    </svg>
    """
  end

  attr :text, :string, required: true
  attr :handles, :map, required: true

  # A Bluesky post with its links, hashtags and mentions marked as they'll
  # be sent. On one line, because it's shown with whitespace-pre-wrap.
  defp bluesky_text(assigns) do
    assigns =
      assign(assigns, :segments, Text.Bluesky.segments(assigns.text, &assigns.handles[&1]))

    ~H"""
    <span
      :for={segment <- @segments}
      class={segment_class(segment, @handles)}
      title={segment_title(segment, @handles)}
      phx-no-format
    >{segment_text(segment)}</span>
    """
  end

  # A handle is called out from the start. Once it's looked up and no
  # account has it, it's marked as going out as plain text.
  defp segment_class({:handle, text}, handles),
    do: if(missing?(text, handles), do: "bsky-mark bsky-mark-missing", else: "bsky-mark")

  defp segment_class({_kind, _text}, _handles), do: "bsky-mark"
  defp segment_class(_text, _handles), do: nil

  defp segment_title({:handle, text}, handles),
    do: if(missing?(text, handles), do: "No Bluesky account has this handle; sent as plain text")

  defp segment_title(_segment, _handles), do: nil

  defp missing?("@" <> handle, handles), do: Map.has_key?(handles, handle)

  defp segment_text({_kind, text}), do: text
  defp segment_text(text), do: text
end
