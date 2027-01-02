defmodule BrilliantFantasticWeb.Admin.ThoughtsLive do
  @moduledoc """
  The admin home for Thoughts: drafts first, newest first, each to open
  again or discard; then every Thought with its Echoes' states, kept
  up to date as their jobs run, and a link to the composer. Clicking a
  Thought opens its page on the site in a new tab. Older Thoughts load a
  page at a time as the list scrolls. Requires sign-in.

  Follow-ups are listed with the chain they belong to, newest chain first:
  the chain's first Thought, then its follow-ups indented under it.

  A `failed` Echo can be retried. An `uncertain` one may or may not have
  posted, so an admin checks the platform and either pastes the address of
  the post (**It posted**) or sends it again (**Send again**).

  **Delete** on a Thought takes it off the site and its Echoes off their
  platforms; **Delete** on a published Echo takes just that Echo off its
  platform while the Thought stays. A deleted Thought stays listed, marked deleted, until all its
  Echoes are, so one that couldn't be deleted can be tried again or
  removed by hand.

  **Import from Bluesky** brings in a post an admin wrote on Bluesky first,
  from its address, as a new Thought (see `Thoughts.import_bluesky_post/1`).
  It sends nothing anywhere.
  """
  use BrilliantFantasticWeb, :live_view

  import BrilliantFantasticWeb.ThoughtComponents, only: [thought_parts: 1]

  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.Echo

  @page_size 25

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Thoughts.subscribe_echoes()

    socket =
      socket
      |> assign(page_title: "admin · thoughts", posting: nil, import_form: nil)
      |> assign(newest: nil, oldest: nil, more?: false, chained: %{})
      |> stream_configure(:chains, dom_id: &"chains-#{&1.id}")
      |> stream(:chains, [])
      |> load_page()
      |> load_drafts()

    {:ok, assign(socket, :thoughts_empty?, is_nil(socket.assigns.newest))}
  end

  @impl true
  def handle_info({:echo_changed, %Echo{thought_id: thought_id}}, socket) do
    {:noreply, refresh_thought(socket, thought_id)}
  end

  @impl true
  def handle_event("discard_draft", %{"id" => id}, socket) do
    case Thoughts.get_draft(id) do
      nil ->
        {:noreply, load_drafts(socket)}

      draft ->
        :ok = Thoughts.discard_draft(draft)
        {:noreply, socket |> put_flash(:info, "Draft discarded.") |> load_drafts()}
    end
  end

  def handle_event("start_import", _params, socket) do
    {:noreply, assign(socket, :import_form, import_form(%{"url" => ""}))}
  end

  def handle_event("cancel_import", _params, socket) do
    {:noreply, assign(socket, :import_form, nil)}
  end

  def handle_event("import_bluesky", %{"import" => %{"url" => url} = params}, socket) do
    case Thoughts.import_bluesky_post(url) do
      {:ok, thought} ->
        {:noreply,
         socket
         |> assign(:import_form, nil)
         |> put_flash(:info, "Imported as Thought ##{thought.number}.")
         |> refresh_thought(thought.id)}

      {:error, message} ->
        {:noreply, assign(socket, :import_form, import_form(params, url: {message, []}))}
    end
  end

  def handle_event("load_more", _params, socket) do
    if socket.assigns.more?,
      do: {:noreply, load_page(socket)},
      else: {:noreply, socket}
  end

  def handle_event("retry", %{"id" => id}, socket) do
    echo = Thoughts.get_echo!(id)

    socket =
      case Thoughts.retry_echo(echo) do
        {:ok, _echo} -> socket
        {:error, _reason} -> put_flash(socket, :error, "That Echo isn't failed any more.")
      end

    {:noreply, refresh_thought(socket, echo.thought_id)}
  end

  def handle_event("send_again", %{"id" => id}, socket) do
    echo = Thoughts.get_echo!(id)

    socket =
      case Thoughts.send_echo_again(echo) do
        {:ok, _echo} -> socket
        {:error, _reason} -> put_flash(socket, :error, "That Echo isn't uncertain any more.")
      end

    {:noreply, refresh_thought(socket, echo.thought_id)}
  end

  def handle_event("delete_thought", %{"id" => id}, socket) do
    thought = Thoughts.get_with_echoes(String.to_integer(id))

    socket =
      case Thoughts.delete_thought(thought) do
        {:ok, _thought} -> put_flash(socket, :info, "Thought ##{thought.number} deleted.")
        {:error, _reason} -> put_flash(socket, :error, "Couldn't delete that Thought.")
      end

    {:noreply, refresh_thought(socket, thought.id)}
  end

  def handle_event("delete_echo", %{"id" => id}, socket) do
    echo = Thoughts.get_echo!(id)

    socket =
      case Thoughts.delete_echo(echo) do
        {:ok, _echo} -> socket
        {:error, _reason} -> put_flash(socket, :error, "That Echo can't be deleted now.")
      end

    {:noreply, refresh_thought(socket, echo.thought_id)}
  end

  def handle_event("start_posted", %{"id" => id}, socket) do
    echo = Thoughts.get_echo!(id)
    previous = socket.assigns.posting

    socket
    |> assign(:posting, %{echo: echo, form: to_form(Thoughts.change_echo_posted(echo))})
    |> refresh_posting(previous)
    |> refresh_thought(echo.thought_id)
    |> then(&{:noreply, &1})
  end

  def handle_event("cancel_posted", _params, socket) do
    previous = socket.assigns.posting

    {:noreply, socket |> assign(:posting, nil) |> refresh_posting(previous)}
  end

  def handle_event("validate_posted", %{"echo" => params}, socket) do
    %{echo: echo} = socket.assigns.posting
    form = echo |> Thoughts.change_echo_posted(params) |> to_form(action: :validate)

    {:noreply,
     socket
     |> assign(:posting, %{echo: echo, form: form})
     |> refresh_thought(echo.thought_id)}
  end

  def handle_event("save_posted", %{"echo" => params}, socket) do
    %{echo: echo} = socket.assigns.posting

    case Thoughts.mark_echo_posted(echo, params) do
      {:ok, _echo} ->
        {:noreply,
         socket
         |> assign(:posting, nil)
         |> refresh_thought(echo.thought_id)}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply,
         socket
         |> assign(:posting, %{echo: echo, form: to_form(changeset, action: :insert)})
         |> refresh_thought(echo.thought_id)}

      {:error, :not_uncertain} ->
        {:noreply,
         socket
         |> assign(:posting, nil)
         |> put_flash(:error, "That Echo isn't uncertain any more.")
         |> refresh_thought(echo.thought_id)}
    end
  end

  # Streams the chains of the next page of older Thoughts. `newest` and
  # `oldest` are the numbers of the first and last Thoughts loaded so far.
  # A chain comes whole with its newest Thought, so a later page skips the
  # older Thoughts of chains already listed. `chained` maps each listed
  # chain to the ids of its Thoughts.
  defp load_page(socket) do
    %{newest: newest, oldest: oldest} = socket.assigns
    opts = if oldest, do: [before: oldest], else: []

    {page, rest} =
      opts
      |> Keyword.put(:limit, @page_size + 1)
      |> Thoughts.list_with_echoes()
      |> Enum.split(@page_size)

    case page do
      [] ->
        assign(socket, :more?, false)

      [first | _] ->
        listed = socket.assigns.chained |> Map.values() |> List.flatten() |> MapSet.new()
        chains = page |> Enum.reject(&(&1.id in listed)) |> Thoughts.admin_chains()

        socket
        |> assign(newest: newest || first.number, oldest: List.last(page).number)
        |> assign(:more?, rest != [])
        |> stream_chains(chains)
    end
  end

  defp stream_chains(socket, chains) do
    chained = Map.merge(socket.assigns.chained, Map.new(chains, &{&1.id, ids(&1)}))
    socket |> assign(:chained, chained) |> stream(:chains, chains)
  end

  # Lists everything loaded so far again, from the top: for when a chain
  # changes shape, or a new one starts.
  defp reload(socket) do
    %{oldest: oldest} = socket.assigns
    chains = [from: oldest] |> Thoughts.list_with_echoes() |> Thoughts.admin_chains()

    socket
    |> assign(:chained, Map.new(chains, &{&1.id, ids(&1)}))
    |> assign(
      newest: chains |> Enum.map(&List.last(&1.thoughts).number) |> Enum.max(fn -> nil end)
    )
    |> assign(:thoughts_empty?, chains == [])
    |> stream(:chains, chains, reset: true)
  end

  # Re-streams the Thought's chain, so its Echoes show their latest state
  # and whether one has the "It posted" form open. A chain that changed
  # shape (a new follow-up, a deleted Thought, one gone from the admin)
  # lists everything again. One on a page not loaded yet is left alone.
  defp refresh_thought(socket, thought_id) do
    %{oldest: oldest, chained: chained} = socket.assigns

    listed? = Enum.any?(Map.values(chained), &(thought_id in &1))

    case Thoughts.get_with_echoes(thought_id) do
      nil ->
        socket

      thought when not listed? and not is_nil(oldest) and thought.number < oldest ->
        socket

      thought when is_nil(oldest) ->
        socket |> assign(:oldest, thought.number) |> reload()

      thought ->
        chain = Thoughts.admin_chain(thought)
        in_admin? = Enum.all?(chain.thoughts, &Thoughts.in_admin?/1)

        if in_admin? and chained[chain.id] == ids(chain),
          do: stream_insert(socket, :chains, chain),
          else: reload(socket)
    end
  end

  defp ids(chain), do: Enum.map(chain.thoughts, & &1.id)

  defp import_form(params, errors \\ []), do: to_form(params, as: :import, errors: errors)

  defp refresh_posting(socket, nil), do: socket
  defp refresh_posting(socket, %{echo: echo}), do: refresh_thought(socket, echo.thought_id)

  defp load_drafts(socket) do
    drafts = Thoughts.list_drafts()

    socket
    |> assign(:drafts_count, length(drafts))
    |> stream(:drafts, drafts, reset: true)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        Thoughts
        <:subtitle>Write one, review it, and send it out.</:subtitle>
        <:actions>
          <button
            :if={!@import_form}
            id="import-bluesky"
            type="button"
            phx-click="start_import"
            class="btn btn-ghost"
          >
            <.icon name="hero-arrow-down-tray" class="size-4" /> Import from Bluesky
          </button>
          <.link id="new-thought" navigate={~p"/admin/thoughts/new"} class="btn btn-primary">
            <.icon name="hero-pencil-square" class="size-4" /> New Thought
          </.link>
        </:actions>
      </.header>

      <.form
        :if={@import_form}
        for={@import_form}
        id="import-bluesky-form"
        phx-submit="import_bluesky"
        class="mb-8 rounded-box border border-base-300 bg-base-200/40 p-4"
      >
        <p class="mb-2 text-sm text-base-content/70">
          Paste the address of a post you wrote on Bluesky. It comes in as a Thought, with its
          photos, and isn't sent anywhere.
        </p>
        <div class="flex flex-wrap items-start gap-2">
          <div class="min-w-64 flex-1">
            <.input
              field={@import_form[:url]}
              type="url"
              placeholder="https://bsky.app/profile/…/post/…"
              autocomplete="off"
              required
              phx-mounted={JS.focus()}
            />
          </div>
          <button
            id="import-bluesky-submit"
            type="submit"
            class="btn btn-primary"
            phx-disable-with="Importing…"
          >
            Import
          </button>
          <button
            id="import-bluesky-cancel"
            type="button"
            phx-click="cancel_import"
            class="btn btn-ghost"
          >
            Cancel
          </button>
        </div>
      </.form>

      <section :if={@drafts_count > 0} id="drafts-section" class="mb-8 space-y-2">
        <h2 class="text-sm font-semibold text-base-content/70">
          Drafts <span class="font-normal text-base-content/50">· {@drafts_count}</span>
        </h2>
        <ol
          id="drafts"
          phx-update="stream"
          class="divide-y divide-base-300 overflow-hidden rounded-box border border-dashed border-base-300"
        >
          <li
            :for={{dom_id, draft} <- @streams.drafts}
            id={dom_id}
            class="group relative flex items-center gap-3 p-4 transition-colors hover:bg-base-200/60"
          >
            <.link
              id={"#{dom_id}-open"}
              navigate={~p"/admin/thoughts/new?draft=#{draft.id}"}
              class="line-clamp-2 min-w-0 flex-1 whitespace-pre-line after:absolute after:inset-0 focus-visible:outline-none focus-visible:after:rounded-box focus-visible:after:ring-2 focus-visible:after:ring-primary"
              phx-no-format
            ><span
                :if={String.trim(draft.body) == ""}
                class="italic text-base-content/50"
              >{draft_summary(draft)}</span><.thought_parts
                :if={String.trim(draft.body) != ""}
                text={draft.body}
              /></.link>
            <span
              :if={draft.images != []}
              class="flex shrink-0 items-center gap-1 text-xs text-base-content/50"
            >
              <.icon name="hero-photo" class="size-3.5" />{length(draft.images)}
            </span>
            <time
              datetime={DateTime.to_iso8601(draft.updated_at)}
              class="shrink-0 text-sm text-base-content/50"
            >
              {Calendar.strftime(draft.updated_at, "%b %-d")}
            </time>
            <button
              id={"#{dom_id}-discard"}
              type="button"
              phx-click="discard_draft"
              phx-value-id={draft.id}
              data-confirm="Discard this draft? It can't be brought back."
              aria-label="Discard draft"
              title="Discard"
              class="btn btn-ghost btn-xs btn-square relative z-10 text-base-content/40 opacity-60 transition hover:text-error hover:opacity-100 focus-visible:opacity-100 group-hover:opacity-100"
            >
              <.icon name="hero-trash" class="size-4" />
            </button>
          </li>
        </ol>
      </section>

      <p
        :if={@thoughts_empty?}
        id="no-thoughts"
        class="rounded-box border border-dashed border-base-300 p-8 text-center text-base-content/70"
      >
        Nothing yet. Your first Thought will show up here.
      </p>

      <ol
        :if={!@thoughts_empty?}
        id="thoughts"
        phx-update="stream"
        phx-viewport-bottom={@more? && "load_more"}
        class="divide-y divide-base-300 overflow-hidden rounded-box border border-base-300"
      >
        <li :for={{dom_id, chain} <- @streams.chains} id={dom_id} class="admin-chain">
          <div
            :for={{thought, index} <- Enum.with_index(chain.thoughts)}
            id={"thoughts-#{thought.id}"}
            data-deleted={thought.deleted_at && "true"}
            class={[
              "group relative p-4 transition-colors",
              index > 0 && "admin-follow-up",
              if(thought.deleted_at, do: "bg-base-200/40", else: "hover:bg-base-200/60")
            ]}
          >
            <div class="flex items-baseline gap-3">
              <span class="font-mono text-sm text-base-content/50">#{thought.number}</span>
              <%= if thought.deleted_at do %>
                <%!-- Its page answers 410, so there's nothing to open. --%>
                <span
                  id={"thoughts-#{thought.id}-body"}
                  class="line-clamp-2 min-w-0 flex-1 whitespace-pre-line text-base-content/50 line-through decoration-base-content/30"
                  data-role="body"
                  phx-no-format
                ><.thought_parts text={thought.body} /></span>
                <span
                  id={"thoughts-#{thought.id}-deleted"}
                  class="badge badge-sm badge-ghost shrink-0 self-center"
                >
                  Deleted
                </span>
              <% else %>
                <%!-- Stretched over the whole row; the controls sit above it. --%>
                <a
                  id={"thoughts-#{thought.id}-link"}
                  href={~p"/thoughts/#{thought.number}"}
                  target="_blank"
                  rel="noopener"
                  class="line-clamp-2 min-w-0 flex-1 whitespace-pre-line after:absolute after:inset-0 focus-visible:outline-none focus-visible:after:rounded-box focus-visible:after:ring-2 focus-visible:after:ring-primary"
                  data-role="body"
                  phx-no-format
                ><.thought_parts text={thought.body} /></a>
              <% end %>
              <time
                datetime={DateTime.to_iso8601(thought.published_at)}
                class="shrink-0 text-sm text-base-content/50"
              >
                {Calendar.strftime(thought.published_at, "%b %-d, %Y")}
              </time>
              <.link
                :if={!thought.deleted_at}
                id={"thoughts-#{thought.id}-follow-up"}
                navigate={~p"/admin/thoughts/new?follows=#{thought.number}"}
                aria-label={"Follow up on Thought ##{thought.number}"}
                title="Follow up"
                class="btn btn-ghost btn-xs btn-square relative z-10 self-center text-base-content/40 opacity-60 transition hover:text-primary hover:opacity-100 focus-visible:opacity-100 group-hover:opacity-100"
              >
                <.icon name="hero-arrow-turn-down-right" class="size-4" />
              </.link>
              <button
                :if={!thought.deleted_at}
                id={"thoughts-#{thought.id}-delete"}
                type="button"
                phx-click="delete_thought"
                phx-value-id={thought.id}
                phx-disable-with="Deleting…"
                data-confirm={delete_confirmation(thought)}
                aria-label={"Delete Thought ##{thought.number}"}
                title="Delete"
                class="btn btn-ghost btn-xs btn-square relative z-10 self-center text-base-content/40 opacity-60 transition hover:text-error hover:opacity-100 focus-visible:opacity-100 group-hover:opacity-100"
              >
                <.icon name="hero-trash" class="size-4" />
              </button>
            </div>

            <p :if={thought.echoes == []} class="mt-2 pl-8 text-sm text-base-content/50">
              Only on the site.
            </p>

            <ul :if={thought.echoes != []} class="mt-3 space-y-2 pl-8">
              <.echo :for={echo <- thought.echoes} echo={echo} posting={@posting} />
            </ul>
          </div>
        </li>
      </ol>

      <%!-- Scrolling to the bottom loads more; the button is there for keyboards. --%>
      <div :if={@more?} class="mt-4 flex justify-center">
        <button
          id="load-more"
          type="button"
          phx-click="load_more"
          phx-disable-with="Loading…"
          class="btn btn-sm btn-ghost"
        >
          Show older Thoughts
        </button>
      </div>
    </Layouts.app>
    """
  end

  attr :echo, Echo, required: true
  attr :posting, :map, default: nil

  defp echo(assigns) do
    assigns =
      assign(assigns,
        name: Thoughts.platform_name(assigns.echo.platform),
        form:
          assigns.posting && assigns.posting.echo.id == assigns.echo.id && assigns.posting.form
      )

    ~H"""
    <li id={"echo-#{@echo.id}"} data-state={@echo.state} class="text-sm">
      <div class="flex flex-wrap items-center gap-x-3 gap-y-1">
        <span class="w-20 font-semibold">{@name}</span>
        <span class="inline-flex items-center gap-1.5" data-role="state">
          <span
            class={[
              "size-2 shrink-0 rounded-full transition-colors",
              dot_color(@echo.state),
              @echo.state == :sending && "animate-pulse"
            ]}
            aria-hidden="true"
          />
          {state_label(@echo, @name)}
        </span>
        <button
          :if={@echo.state == :published}
          id={"echo-#{@echo.id}-delete"}
          type="button"
          phx-click="delete_echo"
          phx-value-id={@echo.id}
          phx-disable-with="Deleting…"
          data-confirm={"Delete this from #{@name}? The Thought stays on the site."}
          class="btn btn-xs btn-ghost relative z-10 -mx-1 px-1.5 text-base-content/60 hover:text-error"
        >
          Delete
        </button>
        <a
          :if={@echo.url && @echo.state in [:published, :delete_failed]}
          id={"echo-#{@echo.id}-link"}
          href={@echo.url}
          target="_blank"
          rel="noopener"
          class="link link-hover relative z-10 inline-flex items-center gap-1"
        >
          View on {@name} <.icon name="hero-arrow-top-right-on-square" class="size-3.5" />
        </a>

        <div class="ml-auto flex items-center gap-2">
          <button
            :if={@echo.state == :failed}
            id={"echo-#{@echo.id}-retry"}
            type="button"
            phx-click="retry"
            phx-value-id={@echo.id}
            phx-disable-with="Retrying…"
            class="btn btn-xs btn-primary relative z-10"
          >
            <.icon name="hero-arrow-path" class="size-3.5" /> Retry
          </button>
          <%= if @echo.state == :uncertain && !@form do %>
            <button
              id={"echo-#{@echo.id}-posted"}
              type="button"
              phx-click="start_posted"
              phx-value-id={@echo.id}
              class="btn btn-xs relative z-10"
            >
              It posted
            </button>
            <button
              id={"echo-#{@echo.id}-send-again"}
              type="button"
              phx-click="send_again"
              phx-value-id={@echo.id}
              phx-disable-with="Sending…"
              data-confirm={"Send this to #{@name} again? Check first that it didn't post, or it will be there twice."}
              class="btn btn-xs btn-primary relative z-10"
            >
              Send again
            </button>
          <% end %>
          <button
            :if={@echo.state == :delete_failed}
            id={"echo-#{@echo.id}-delete-again"}
            type="button"
            phx-click="delete_echo"
            phx-value-id={@echo.id}
            phx-disable-with="Deleting…"
            class="btn btn-xs relative z-10"
          >
            <.icon name="hero-arrow-path" class="size-3.5" /> Try again
          </button>
        </div>
      </div>

      <p
        :if={
          @echo.last_error &&
            @echo.state in [:pending, :failed, :uncertain, :deleting, :delete_failed]
        }
        class="mt-1 pl-23 text-base-content/60"
        data-role="error"
      >
        {@echo.last_error}
      </p>

      <.form
        :if={@form}
        for={@form}
        id={"echo-#{@echo.id}-posted-form"}
        phx-change="validate_posted"
        phx-submit="save_posted"
        class="relative z-10 mt-2 flex flex-wrap items-start gap-2 pl-23"
      >
        <div class="min-w-64 flex-1">
          <.input
            field={@form[:url]}
            type="url"
            placeholder={"The post's address on #{@name}"}
            autocomplete="off"
            phx-mounted={JS.focus()}
          />
        </div>
        <button type="submit" class="btn btn-sm btn-primary" phx-disable-with="Saving…">
          Save
        </button>
        <button type="button" phx-click="cancel_posted" class="btn btn-sm btn-ghost">
          Cancel
        </button>
      </.form>
    </li>
    """
  end

  defp state_label(%Echo{state: :pending, last_error: error}, _name) when is_binary(error),
    do: "Trying again soon"

  defp state_label(%Echo{state: :deleting, last_error: error}, _name) when is_binary(error),
    do: "Trying to delete again soon"

  defp state_label(%Echo{state: :uncertain}, name), do: "Might have posted. Check #{name}."

  defp state_label(%Echo{state: state}, _name) do
    case state do
      :pending -> "Waiting to send"
      :sending -> "Sending…"
      :published -> "Published"
      :failed -> "Failed"
      :removed -> "Removed from the platform"
      :deleting -> "Deleting…"
      :deleted -> "Deleted"
      :delete_failed -> "Couldn't delete. Remove it by hand."
    end
  end

  defp delete_confirmation(%{echoes: []}),
    do: "Delete this Thought? Its page will say it's gone."

  defp delete_confirmation(%{echoes: echoes}) do
    names =
      echoes
      |> Enum.reject(&(&1.state in [:deleted, :removed]))
      |> Enum.map(&Thoughts.platform_name(&1.platform))

    case names do
      [] -> delete_confirmation(%{echoes: []})
      names -> "Delete this Thought from the site and from #{Enum.join(names, " and ")}?"
    end
  end

  defp dot_color(state) when state in [:pending, :sending, :deleting], do: "bg-info"
  defp dot_color(:published), do: "bg-success"
  defp dot_color(state) when state in [:failed, :delete_failed], do: "bg-error"
  defp dot_color(:uncertain), do: "bg-warning"
  defp dot_color(_state), do: "bg-base-300"

  defp draft_summary(%{images: [_]}), do: "1 photo, no text yet"
  defp draft_summary(%{images: [_ | _] = images}), do: "#{length(images)} photos, no text yet"
  defp draft_summary(_draft), do: "Empty draft"
end
