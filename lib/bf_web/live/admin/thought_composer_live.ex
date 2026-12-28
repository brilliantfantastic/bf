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

          <div class="composer-tear" aria-hidden="true"></div>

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

  # The site's mark: "bf" in its display font, as the wordmark is set,
  # in black and white.
  defp platform_logo(%{platform: "site"} = assigns) do
    ~H"""
    <span
      class="inline-flex size-4 shrink-0 items-center justify-center rounded-[3px] bg-base-content pb-px font-display text-[0.6rem] leading-none text-base-100"
      aria-hidden="true"
    >
      bf
    </span>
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
