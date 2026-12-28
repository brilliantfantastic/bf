defmodule BrilliantFantasticWeb.Admin.ThoughtComposerLive do
  @moduledoc """
  Where Jamie writes a Thought and publishes it. Requires sign-in.

  Two steps on one page, made for a phone:

    * **Compose:** the text, the Bluesky and LinkedIn switches, and the
      Bluesky thread split, shown as the text is written. The last link
      gets a card, fetched in the background, which Jamie can remove.
    * **Review:** exactly what each platform gets and the site page.
      Confirm publishes it (see `BrilliantFantastic.Thoughts.publish/2`).

  Until it's published, the text is kept in this browser (localStorage),
  so a reload or a closed tab doesn't lose it. Publishing clears it.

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
       restored?: false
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

  # The draft the browser kept, sent once when the page connects.
  def handle_event("restore", %{"body" => body}, socket) do
    if socket.assigns.body == "" and String.trim(body) != "" do
      {:noreply, socket |> put_body(body) |> assign(:restored?, true) |> maybe_fetch_card()}
    else
      {:noreply, socket}
    end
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
       assign(socket,
         step: :review,
         number: number,
         thought: preview_thought(socket.assigns, number)
       )}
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
         |> push_event("draft:clear", %{})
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

  ## State

  defp put_body(socket, body) do
    socket
    |> assign(body: body, form: to_form(%{"body" => body}, as: :thought))
    |> put_previews()
  end

  # The card follows the last link. A new link starts a fetch; a link Jamie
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
    linkedin = Text.single_post(body, card_url)

    linkedin_over? = String.length(linkedin) > Text.linkedin_limit()

    assign(socket,
      thread: Text.bluesky_thread(body, card_url),
      linkedin: linkedin,
      linkedin_over?: linkedin_over?,
      # Something to say, and short enough for every platform switched on.
      ready?: String.trim(body) != "" and not ("linkedin" in socket.assigns.on and linkedin_over?)
    )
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
      <div id="thought-draft" phx-hook=".ThoughtDraft">
        <div :if={@step == :compose} id="composer" class="space-y-6 pb-28">
          <.header>
            New Thought
            <:subtitle>Written once, echoed where it's switched on.</:subtitle>
          </.header>

          <.form for={@form} id="thought-form" phx-change="change" phx-submit="review">
            <label for="thought-body" class="sr-only">Thought</label>
            <textarea
              id="thought-body"
              name={@form[:body].name}
              rows="7"
              phx-debounce="400"
              placeholder="What's on your mind?"
              class="w-full resize-y rounded-box border border-base-300 bg-base-100 p-4 text-lg leading-relaxed transition focus:border-primary focus:outline-none focus:ring-2 focus:ring-primary/20"
            >{Phoenix.HTML.Form.normalize_value("textarea", @form[:body].value)}</textarea>
            <p class="mt-1 text-xs text-base-content/60">
              A line with only <code>---</code> starts a new Bluesky post.
            </p>
            <p :if={@restored?} id="draft-restored" class="mt-1 text-xs text-base-content/60">
              <.icon name="hero-arrow-uturn-left" class="size-3" /> Picked up where you left off.
            </p>
          </.form>

          <div id="link-card-slot">
            <div
              :if={@card_loading?}
              id="link-card-loading"
              class="flex animate-pulse items-center gap-3 rounded-box border border-base-300 p-3 text-sm text-base-content/60"
            >
              <.icon name="hero-link" class="size-4" /> Fetching a preview of {Text.site(@card_url)}…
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

          <fieldset id="platforms" class="space-y-2">
            <legend class="mb-2 text-sm font-semibold">Echo to</legend>
            <.switch
              :for={platform <- Thoughts.platforms()}
              platform={platform}
              on={platform in @on}
              reconnect?={@connections[platform].reconnect?}
              note={note(platform, @linkedin)}
            />
          </fieldset>

          <section :if={"bluesky" in @on and @thread != []} id="bluesky-split" class="space-y-2">
            <h2 class="text-sm font-semibold">
              Bluesky thread · {length(@thread)} {if length(@thread) == 1, do: "post", else: "posts"}
            </h2>
            <ol class="space-y-2">
              <li
                :for={{post, index} <- Enum.with_index(@thread, 1)}
                id={"bluesky-split-#{index}"}
                class="rounded-box border border-base-300 p-3 text-sm"
              >
                <p class="whitespace-pre-wrap"><.linked_text text={post} /></p>
                <span class="mt-1 block text-right text-xs text-base-content/50">
                  {String.length(post)}/{Text.bluesky_limit()}
                </span>
              </li>
            </ol>
          </section>

          <div class="fixed inset-x-0 bottom-0 border-t border-base-300 bg-base-100/90 px-4 py-3 backdrop-blur">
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

          <section :if={"bluesky" in @on} id="review-bluesky" class="space-y-2">
            <h2 class="text-sm font-semibold">Bluesky</h2>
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
                <p class="whitespace-pre-wrap"><.linked_text text={post} /></p>
                <div :if={@card && index == card_post(@thread, @card)} class="mt-3">
                  <.card card={@card} />
                </div>
              </li>
            </ol>
          </section>

          <section :if={"linkedin" in @on} id="review-linkedin" class="space-y-2">
            <h2 class="text-sm font-semibold">LinkedIn</h2>
            <div class="rounded-box border border-base-300 p-4">
              <p class="mb-2 text-sm font-semibold">{@connections["linkedin"].account}</p>
              <p class="whitespace-pre-wrap">{@linkedin}</p>
              <div :if={@card} class="mt-3"><.card card={@card} /></div>
            </div>
          </section>

          <section id="review-site" class="space-y-2">
            <h2 class="text-sm font-semibold">bf.lol/thoughts/{@number}</h2>
            <div class="composer-site-preview overflow-hidden rounded-box border border-base-300">
              <.logbook_show thought={@thought} chain={[@thought]} />
            </div>
          </section>

          <div class="fixed inset-x-0 bottom-0 border-t border-base-300 bg-base-100/90 px-4 py-3 backdrop-blur">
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
      </div>
    </Layouts.app>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".ThoughtDraft">
      // Keeps the unsent text in this browser until it's published.
      const KEY = "bf:thought-draft"

      export default {
        mounted() {
          const saved = localStorage.getItem(KEY)
          const textarea = this.el.querySelector("#thought-body")
          if (saved && textarea && textarea.value === "") this.pushEvent("restore", {body: saved})

          this.el.addEventListener("input", e => {
            if (e.target.id !== "thought-body") return
            if (e.target.value.trim() === "") localStorage.removeItem(KEY)
            else localStorage.setItem(KEY, e.target.value)
          })

          this.handleEvent("draft:clear", () => localStorage.removeItem(KEY))
        }
      }
    </script>
    """
  end

  defp note("linkedin", linkedin),
    do: "#{format_count(String.length(linkedin))}/#{format_count(Text.linkedin_limit())}"

  defp note("bluesky", _linkedin), do: "Split at #{Text.bluesky_limit()} characters"

  defp format_count(n) when n >= 1000,
    do: "#{div(n, 1000)},#{n |> rem(1000) |> Integer.to_string() |> String.pad_leading(3, "0")}"

  defp format_count(n), do: Integer.to_string(n)

  attr :platform, :string, required: true
  attr :on, :boolean, required: true
  attr :reconnect?, :boolean, required: true
  attr :note, :string, required: true

  defp switch(assigns) do
    assigns = assign(assigns, :name, @names[assigns.platform])

    ~H"""
    <div
      id={"platform-#{@platform}"}
      class="flex items-center gap-3 rounded-box border border-base-300 px-4 py-3"
    >
      <div class="min-w-0 flex-1">
        <p class="font-medium">{@name}</p>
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
    """
  end

  # The Bluesky post the card goes with: the one holding its link, or the
  # last post when the card stands in for a link at the end.
  defp card_post(thread, card) do
    case Enum.find_index(thread, &String.contains?(&1, card.url)) do
      nil -> length(thread)
      index -> index + 1
    end
  end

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

  attr :text, :string, required: true

  # On one line, because it's shown with whitespace-pre-wrap.
  defp linked_text(assigns) do
    ~H"""
    <span :for={part <- Text.linkify(@text)} class={is_tuple(part) && "text-primary"} phx-no-format>{part_text(part)}</span>
    """
  end

  defp part_text({:link, url}), do: url
  defp part_text(text), do: text
end
