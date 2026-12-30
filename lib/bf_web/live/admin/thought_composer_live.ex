defmodule BrilliantFantasticWeb.Admin.ThoughtComposerLive do
  @moduledoc """
  Where an admin writes a Thought and publishes it. Requires sign-in.

  Two steps on one page, made for a phone:

    * **Compose:** the text, up to 4 photos with alt text, the Bluesky
      and LinkedIn switches, and the Bluesky thread split, shown as the
      text is written. The last link gets a card, fetched in the
      background, which the admin can remove.
    * **Review:** the site page first, then exactly what each platform
      gets, each with its switch, so a platform can be turned on or off
      without going back. Confirm publishes it (see `BrilliantFantastic.Thoughts.publish/2`).

  Bluesky posts show their links, hashtags and mentions as Bluesky will.
  Mentions are looked up in the background when the admin reviews, so a
  handle that doesn't exist stays plain, as it will on Bluesky.

  Photos upload through the server, JPEG only, so Safari converts an
  iPhone's HEIC. Each one is processed and stored as soon as it arrives
  (see `BrilliantFantastic.Thoughts.Photo`), so the review shows the very
  JPEG that's published. Every photo needs alt text before review.

  It's saved as a draft as it's written, once there's text or a photo,
  and the address becomes `?draft=<id>`, so leaving and coming back keeps
  the work. **Save draft** saves it and goes back to the list, where
  drafts wait to be opened again. Publishing deletes the draft.

  Opened with `?follows=<number>`, it writes a follow-up to that Thought,
  or to the last in its chain. On Bluesky the follow-up replies to the
  Thought it follows, and on LinkedIn it's a comment on the chain's first
  post, when that one is on the platform and the connection may comment;
  until LinkedIn allows that, it's a post of its own that links back.

  The switches start as they were on the last Thought. A platform whose
  connection needs renewing is off, with a link to reconnect it.
  """
  use BrilliantFantasticWeb, :live_view

  import BrilliantFantasticWeb.ThoughtComponents, only: [logbook_show: 1]

  require Logger

  alias BrilliantFantastic.{Connections, Media, Thoughts}
  alias BrilliantFantastic.Thoughts.{Image, LinkCard, LinkPreview, Photo, Text, Thought}
  alias BrilliantFantastic.Thoughts.Publishers.LinkedIn, as: LinkedInPublisher

  @max_photos 4
  @max_photo_bytes 20_000_000

  @impl true
  def mount(params, _session, socket) do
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
       # Each photo as it's stored: %{id, status: :storing | :ready, key,
       # width, height, alt}, in the order they were added.
       photos: [],
       photo_error: nil,
       # Handle => DID, or nil for no such account. Filled in on review.
       handles: %{}
     )
     |> assign(draft: nil, draft_patched?: params["draft"] != nil, follows: nil)
     |> put_follows(follows_param(params["follows"]))
     |> allow_upload(:photos,
       # JPEG only, and named first: Safari converts a chosen HEIC to it.
       accept: ~w(image/jpeg .jpg .jpeg),
       max_entries: @max_photos,
       max_file_size: @max_photo_bytes,
       auto_upload: true,
       progress: &handle_progress/3
     )
     |> put_body("")
     |> open_draft(params["draft"])}
  end

  @impl true
  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  # The Thought `?follows=<number>` names, or the last in its chain.
  defp follows_param(number) do
    with number when is_binary(number) <- number,
         {number, ""} <- Integer.parse(number),
         %Thought{} = thought <- Thoughts.get_by_number(number) do
      Thoughts.to_follow(thought.id)
    else
      _none -> nil
    end
  end

  # Picks up a draft where it was left. Its platforms are switched on only
  # where they're still connected. A card it had shows again; a link
  # without one stays without, as the admin may have removed it.
  defp open_draft(socket, nil), do: socket

  defp open_draft(socket, id) do
    case Thoughts.get_draft(id) do
      nil ->
        socket

      draft ->
        connected = for {p, %{reconnect?: false}} <- socket.assigns.connections, do: p
        card = draft.link_card && Map.put(Map.from_struct(draft.link_card), :image_url, nil)
        link = Text.card_link(draft.body)

        photos =
          draft.images
          |> Enum.with_index()
          |> Enum.map(fn {image, index} ->
            image |> Map.from_struct() |> Map.merge(%{id: "draft-#{index}", status: :ready})
          end)

        socket
        |> assign(
          draft: draft,
          page_title: "admin · draft",
          on: MapSet.new(Enum.filter(draft.platforms, &(&1 in connected))),
          photos: photos,
          card: card,
          card_url: if(card, do: card.url, else: link),
          dismissed: if(card || is_nil(link), do: MapSet.new(), else: MapSet.new([link]))
        )
        |> put_follows(draft.follows_id && Thoughts.to_follow(draft.follows_id))
        |> put_body(draft.body)
    end
  end

  # Saves the work as a draft, once there's something to keep. A new one
  # gets its own address, so a reload opens it again. Photos still being
  # stored are saved once they're ready.
  defp autosave(socket) do
    %{draft: draft, body: body, photos: photos} = socket.assigns
    something? = draft != nil or String.trim(body) != "" or photos != []

    if something?, do: save_draft(socket), else: socket
  end

  defp save_draft(socket) do
    attrs = %{
      body: socket.assigns.body,
      images: for(%{status: :ready} = photo <- socket.assigns.photos, do: image_attrs(photo)),
      link_card: card_attrs(socket.assigns.card),
      platforms: socket.assigns.on |> MapSet.to_list() |> Enum.sort(),
      follows_id: socket.assigns.follows && socket.assigns.follows.id
    }

    case Thoughts.save_draft(socket.assigns.draft, attrs) do
      {:ok, draft} ->
        socket = assign(socket, :draft, draft)

        if socket.assigns.draft_patched?,
          do: socket,
          else:
            socket
            |> assign(:draft_patched?, true)
            |> push_patch(to: ~p"/admin/thoughts/new?draft=#{draft.id}", replace: true)

      {:error, changeset} ->
        Logger.warning("Couldn't save the draft: #{inspect(changeset.errors)}")
        socket
    end
  end

  # The Thought this one follows up on, and whether the follow-up replies
  # to it on Bluesky and comments on LinkedIn.
  defp put_follows(socket, follows) do
    followed = follows && %Thought{follows_id: follows.id}
    on_linkedin = followed && Thoughts.followed_echo(followed, "linkedin")

    # A comment once the LinkedIn connection may comment; until then, a
    # post of its own that links back to the one it follows.
    linkedin_comment? =
      Connections.linkedin_comments?(Connections.get_connection(:linkedin)) and
        LinkedInPublisher.comment_on(on_linkedin) != nil

    assign(socket,
      follows: follows,
      bluesky_reply?: followed != nil and Thoughts.followed_echo(followed, "bluesky") != nil,
      linkedin_comment?: linkedin_comment?,
      linkedin_follows_url: if(on_linkedin && not linkedin_comment?, do: on_linkedin.url)
    )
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
  def handle_event("change", %{"thought" => %{"body" => body}} = params, socket) do
    {:noreply,
     socket
     |> put_alts(params["photos"] || %{})
     |> put_body(body)
     |> limit_photos()
     |> maybe_fetch_card()
     |> autosave()}
  end

  def handle_event("remove_photo", %{"id" => id}, socket) do
    photos = Enum.reject(socket.assigns.photos, &(&1.id == id))
    {:noreply, socket |> assign(photos: photos, photo_error: nil) |> put_previews() |> autosave()}
  end

  def handle_event("cancel_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :photos, ref)}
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

    socket = socket |> assign(:on, on) |> put_previews()
    socket = if socket.assigns.step == :review, do: resolve_handles(socket), else: socket

    {:noreply, autosave(socket)}
  end

  def handle_event("clear_follows", _params, socket) do
    {:noreply, socket |> put_follows(nil) |> put_previews() |> autosave()}
  end

  def handle_event("remove_card", _params, socket) do
    {:noreply,
     socket
     |> assign(
       card: nil,
       card_loading?: false,
       dismissed: MapSet.put(socket.assigns.dismissed, socket.assigns.card_url)
     )
     |> put_previews()
     |> autosave()}
  end

  def handle_event("save_draft", _params, socket) do
    {:noreply,
     socket
     |> save_draft()
     |> put_flash(:info, "Draft saved.")
     |> push_navigate(to: ~p"/admin/thoughts")}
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
    attrs = %{
      body: socket.assigns.body,
      link_card: card_attrs(socket.assigns.card),
      images: Enum.map(socket.assigns.photos, &image_attrs/1),
      follows_id: socket.assigns.follows && socket.assigns.follows.id
    }

    platforms = MapSet.to_list(socket.assigns.on)

    case socket.assigns.ready? &&
           Thoughts.publish(attrs, platforms, draft: socket.assigns.draft) do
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

      {:noreply,
       socket |> assign(card: card, card_loading?: false) |> put_previews() |> autosave()}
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

  def handle_async({:photo, id}, result, socket) do
    socket =
      case result do
        {:ok, {:ok, stored}} ->
          update_photo(socket, id, &Map.merge(&1, Map.put(stored, :status, :ready)))

        {:ok, {:error, :unreadable}} ->
          drop_photo(socket, id, "A photo couldn't be read. Choose a JPEG.")

        failed ->
          Logger.warning("Couldn't store a photo: #{inspect(failed)}")
          drop_photo(socket, id, "A photo couldn't be uploaded. Try it again.")
      end

    {:noreply, socket |> put_previews() |> autosave()}
  end

  ## Photos

  # A finished upload is read, then processed and stored in the
  # background, while the admin writes its alt text.
  defp handle_progress(:photos, %{done?: true} = entry, socket) do
    if length(socket.assigns.photos) >= @max_photos do
      {:noreply, cancel_upload(socket, :photos, entry.ref)}
    else
      bytes =
        consume_uploaded_entry(socket, entry, fn %{path: path} -> {:ok, File.read!(path)} end)

      photo = %{id: entry.ref, status: :storing, key: nil, width: nil, height: nil, alt: ""}

      {:noreply,
       socket
       |> assign(photos: socket.assigns.photos ++ [photo], photo_error: nil)
       |> put_previews()
       |> start_async({:photo, entry.ref}, fn -> Photo.store(bytes) end)}
    end
  end

  defp handle_progress(:photos, _entry, socket), do: {:noreply, socket}

  # Uploads past the limit, counting photos already added, are cancelled.
  defp limit_photos(socket) do
    room = @max_photos - length(socket.assigns.photos)

    socket.assigns.uploads.photos.entries
    |> Enum.drop(max(room, 0))
    |> Enum.reduce(socket, &cancel_upload(&2, :photos, &1.ref))
  end

  defp put_alts(socket, alts) do
    photos =
      Enum.map(socket.assigns.photos, fn photo ->
        case alts[photo.id] do
          %{"alt" => alt} -> %{photo | alt: alt}
          _missing -> photo
        end
      end)

    assign(socket, :photos, photos)
  end

  defp update_photo(socket, id, fun) do
    photos = Enum.map(socket.assigns.photos, &if(&1.id == id, do: fun.(&1), else: &1))
    assign(socket, :photos, photos)
  end

  defp drop_photo(socket, id, message) do
    assign(socket,
      photos: Enum.reject(socket.assigns.photos, &(&1.id == id)),
      photo_error: message
    )
  end

  defp photos_ready?(photos),
    do: Enum.all?(photos, &(&1.status == :ready and String.trim(&1.alt) != ""))

  defp image_attrs(photo), do: Map.take(photo, [:key, :alt, :width, :height])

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
    # On the platforms, photos win over the card, and the link stays in
    # the text. The site shows both.
    platform_card = if socket.assigns.photos == [], do: card
    linkedin = linkedin_text(socket.assigns, platform_card)
    linkedin_over? = String.length(linkedin) > linkedin_limit(socket.assigns)

    assign(socket,
      platform_card: platform_card,
      thread: Text.Bluesky.thread(body, platform_card && platform_card.url),
      linkedin: linkedin,
      linkedin_over?: linkedin_over?,
      # Something to say, short enough for every platform switched on, and
      # every photo stored, with alt text.
      ready?:
        String.trim(body) != "" and not ("linkedin" in socket.assigns.on and linkedin_over?) and
          photos_ready?(socket.assigns.photos)
    )
  end

  # A follow-up's comment links back to the Thought when it leaves the
  # photos out. Its number is only known for sure on publishing, so the
  # next one stands in.
  defp linkedin_text(%{linkedin_comment?: true} = assigns, _card) do
    link_back =
      if assigns.photos != [],
        do: BrilliantFantasticWeb.Endpoint.url() <> "/thoughts/#{Thoughts.next_number()}"

    Text.LinkedIn.comment(assigns.body, link_back)
  end

  defp linkedin_text(assigns, card),
    do: Text.LinkedIn.post(assigns.body, card && card.url, assigns.linkedin_follows_url)

  defp linkedin_limit(%{linkedin_comment?: true}), do: Text.LinkedIn.comment_limit()
  defp linkedin_limit(_assigns), do: Text.LinkedIn.limit()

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

  # The chain as the site will show it, ending with the new Thought.
  defp site_chain(nil, thought), do: [thought]
  defp site_chain(follows, thought), do: Thoughts.chain(follows) ++ [thought]

  defp card_attrs(nil), do: nil
  defp card_attrs(card), do: Map.take(card, [:url, :title, :description, :image_key])

  # The Thought as the site will show it, for the review step.
  defp preview_thought(assigns, number) do
    %Thought{
      number: number,
      body: assigns.body,
      published_at: DateTime.utc_now(:second),
      link_card: assigns.card && struct(LinkCard, card_attrs(assigns.card)),
      images: Enum.map(assigns.photos, &struct(Image, image_attrs(&1))),
      echoes: [],
      follows: assigns.follows,
      follows_id: assigns.follows && assigns.follows.id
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
            <.following :if={@follows} thought={@follows} />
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

              <.photos photos={@photos} upload={@uploads.photos} error={@photo_error} />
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
              <.reply_note
                :if={platform == "bluesky" and @follows}
                id="bluesky-reply-note"
                follows={@follows}
                reply?={@bluesky_reply?}
              />
              <ol
                :if={platform == "bluesky"}
                id="bluesky-split"
                class="bsky-thread"
              >
                <li :for={{post, index} <- Enum.with_index(@thread, 1)} id={"bluesky-split-#{index}"}>
                  <p class="whitespace-pre-wrap text-sm" phx-no-format><.bluesky_text text={post} handles={@handles} /></p>
                  <p
                    :if={@photos != [] and index == 1}
                    id="bluesky-split-photos"
                    class="mt-2 flex items-center gap-1.5 text-xs text-base-content/60"
                  >
                    <.icon name="hero-photo" class="size-3.5" />
                    {photo_count(@photos)}
                  </p>
                  <p
                    :if={@platform_card && index == card_post(@thread, @platform_card)}
                    id="bluesky-split-card"
                    class="mt-2 flex items-center gap-1.5 text-xs text-base-content/60"
                  >
                    <.icon name="hero-link" class="size-3.5" />
                    Link card · {Text.site(@platform_card.url)}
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
            <p
              :if={@draft}
              id="draft-saved"
              class="mr-auto flex items-center gap-1 text-xs text-base-content/50"
            >
              <.icon name="hero-check" class="size-3.5" /> Draft saved
            </p>
            <p :if={"linkedin" in @on and @linkedin_over?} class="text-sm text-error">
              Too long for LinkedIn.
            </p>
            <p
              :if={not photos_ready?(@photos)}
              id="photos-not-ready"
              class="text-sm text-base-content/70"
            >
              {photos_waiting(@photos)}
            </p>
            <button
              id="save-draft-button"
              type="button"
              phx-click="save_draft"
              disabled={is_nil(@draft) and String.trim(@body) == "" and @photos == []}
              class="btn btn-ghost transition"
            >
              Save draft
            </button>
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

        <.review_section id="review-site" platform="site">
          <:title>bf.lol/thoughts/{@number}</:title>
          <div class="composer-site-preview overflow-hidden rounded-box border border-base-300">
            <.logbook_show thought={@thought} chain={site_chain(@follows, @thought)} />
          </div>
        </.review_section>

        <.review_section
          :if={not @connections["bluesky"].reconnect?}
          id="review-bluesky"
          platform="bluesky"
        >
          <:title>Bluesky</:title>
          <:action>
            <.toggle id="review-switch-bluesky" platform="bluesky" on={"bluesky" in @on} />
          </:action>
          <.echo_off :if={"bluesky" not in @on} id="review-bluesky-off" platform="bluesky" />
          <.reply_note
            :if={"bluesky" in @on and @follows}
            id="review-bluesky-reply-note"
            follows={@follows}
            reply?={@bluesky_reply?}
            class="mb-2"
          />
          <ol
            :if={"bluesky" in @on}
            class="space-y-0 overflow-hidden rounded-box border border-base-300"
          >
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
              <.review_photos
                :if={@photos != [] and index == 1}
                id="review-bluesky-photos"
                photos={@photos}
              />
              <div :if={@platform_card && index == card_post(@thread, @platform_card)} class="mt-3">
                <.card card={@platform_card} />
              </div>
            </li>
          </ol>
        </.review_section>

        <.review_section
          :if={not @connections["linkedin"].reconnect?}
          id="review-linkedin"
          platform="linkedin"
        >
          <:title>LinkedIn</:title>
          <:action>
            <.toggle id="review-switch-linkedin" platform="linkedin" on={"linkedin" in @on} />
          </:action>
          <.echo_off :if={"linkedin" not in @on} id="review-linkedin-off" platform="linkedin" />
          <p
            :if={"linkedin" in @on and @linkedin_over?}
            id="review-linkedin-too-long"
            class="mb-2 text-sm text-error"
          >
            Too long for LinkedIn. Turn it off, or go back and shorten it.
          </p>
          <p
            :if={"linkedin" in @on and @linkedin_comment?}
            id="review-linkedin-comment-note"
            class="mb-2 flex items-center gap-1.5 text-xs text-base-content/60"
          >
            <.icon name="hero-chat-bubble-left" class="size-3.5" />
            A comment on the first post of #{@follows.number}'s chain, with no photos or card.
          </p>
          <p
            :if={"linkedin" in @on and @linkedin_follows_url}
            id="review-linkedin-follow-note"
            class="mb-2 flex items-center gap-1.5 text-xs text-base-content/60"
          >
            <.icon name="hero-link" class="size-3.5" />
            A post of its own, ending with a link to #{@follows.number}'s post on LinkedIn.
          </p>
          <div :if={"linkedin" in @on} class="rounded-box border border-base-300 p-4">
            <p class="mb-2 text-sm font-semibold">{@connections["linkedin"].account}</p>
            <p class="whitespace-pre-wrap">{@linkedin}</p>
            <.review_photos
              :if={@photos != [] and not @linkedin_comment?}
              id="review-linkedin-photos"
              photos={@photos}
            />
            <div :if={@platform_card && not @linkedin_comment?} class="mt-3">
              <.card card={@platform_card} />
            </div>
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
              disabled={not @ready?}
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

  defp note("linkedin", %{linkedin: linkedin} = assigns) do
    count = "#{format_count(String.length(linkedin))}/#{format_count(linkedin_limit(assigns))}"
    if assigns.linkedin_comment?, do: "A comment · #{count}", else: count
  end

  defp note("bluesky", %{thread: []}), do: "Split at #{Text.Bluesky.limit()} characters"
  defp note("bluesky", %{thread: [_]}), do: "One post"
  defp note("bluesky", %{thread: thread}), do: "A thread of #{length(thread)} posts"

  defp format_count(n) when n >= 1000,
    do: "#{div(n, 1000)},#{n |> rem(1000) |> Integer.to_string() |> String.pad_leading(3, "0")}"

  defp format_count(n), do: Integer.to_string(n)

  defp photo_count([_]), do: "1 photo"
  defp photo_count(photos), do: "#{length(photos)} photos"

  attr :id, :string, required: true
  attr :photos, :list, required: true

  # The photos as a platform shows them on a post: a grid, alt text on each.
  defp review_photos(assigns) do
    ~H"""
    <ul
      id={@id}
      class={["review-photos mt-3", "review-photos-#{length(@photos)}"]}
    >
      <li :for={photo <- @photos}>
        <img src={Media.url(photo.key)} alt={photo.alt} />
      </li>
    </ul>
    """
  end

  defp photos_waiting(photos) do
    if Enum.any?(photos, &(&1.status == :storing)),
      do: "Uploading photos…",
      else: "Every photo needs alt text."
  end

  attr :photos, :list, required: true
  attr :upload, Phoenix.LiveView.UploadConfig, required: true
  attr :error, :string, default: nil

  # The photos: each one stored, or on its way, with its alt text, and a
  # button to add more while there's room.
  defp photos(assigns) do
    assigns =
      assign(assigns,
        room?:
          length(assigns.photos) + length(assigns.upload.entries) < assigns.upload.max_entries,
        errors:
          Enum.map(upload_errors(assigns.upload), &upload_error/1) ++
            for(
              entry <- assigns.upload.entries,
              error <- upload_errors(assigns.upload, entry),
              do: upload_error(error)
            )
      )

    ~H"""
    <div id="photos" class="mt-4 space-y-3" phx-drop-target={@upload.ref}>
      <ul :if={@photos != [] or @upload.entries != []} id="photo-list" class="composer-photos">
        <li :for={photo <- @photos} id={"photo-#{photo.id}"} class="composer-photo">
          <div class="composer-photo-frame">
            <img :if={photo.key} src={Media.url(photo.key)} alt="" />
            <span :if={photo.status == :storing} class="composer-photo-busy">
              <.icon name="hero-arrow-path" class="size-5 animate-spin" />
              <span class="sr-only">Uploading</span>
            </span>
            <button
              id={"remove-photo-#{photo.id}"}
              type="button"
              phx-click="remove_photo"
              phx-value-id={photo.id}
              class="btn btn-circle btn-xs absolute top-1.5 right-1.5 shadow"
              aria-label="Remove this photo"
            >
              <.icon name="hero-x-mark" class="size-4" />
            </button>
          </div>
          <label for={"photo-alt-#{photo.id}"} class="sr-only">Alt text</label>
          <textarea
            id={"photo-alt-#{photo.id}"}
            name={"photos[#{photo.id}][alt]"}
            rows="2"
            phx-debounce="400"
            placeholder="Describe the photo"
            class={[
              "w-full resize-none rounded-field border bg-base-100 p-2 text-sm transition focus:border-primary focus:outline-none focus:ring-2 focus:ring-primary/20",
              if(String.trim(photo.alt) == "", do: "border-warning/70", else: "border-base-300")
            ]}
          >{photo.alt}</textarea>
        </li>
        <li :for={entry <- @upload.entries} id={"upload-#{entry.ref}"} class="composer-photo">
          <div class="composer-photo-frame">
            <.live_img_preview entry={entry} />
            <span class="composer-photo-busy">
              <span class="radial-progress text-xs" style={"--value:#{entry.progress};--size:2.5rem"}>
                {entry.progress}%
              </span>
            </span>
            <button
              type="button"
              phx-click="cancel_upload"
              phx-value-ref={entry.ref}
              class="btn btn-circle btn-xs absolute top-1.5 right-1.5 shadow"
              aria-label="Cancel this upload"
            >
              <.icon name="hero-x-mark" class="size-4" />
            </button>
          </div>
        </li>
      </ul>

      <p :for={error <- Enum.uniq(@errors)} class="text-sm text-error">{error}</p>
      <p :if={@error} id="photo-error" class="text-sm text-error">{@error}</p>

      <%!-- The input stays while there's no room, so uploads in flight finish. --%>
      <label id="add-photos" class={["btn btn-sm btn-outline gap-2", not @room? && "hidden"]}>
        <.icon name="hero-photo" class="size-4" /> Add photos
        <span class="text-xs font-normal text-base-content/60">up to {@upload.max_entries}</span>
        <.live_file_input upload={@upload} class="sr-only" />
      </label>
    </div>
    """
  end

  defp upload_error(:too_large), do: "A photo is over 20 MB."
  defp upload_error(:not_accepted), do: "Photos must be JPEGs."
  defp upload_error(:too_many_files), do: "A Thought can have up to 4 photos."
  defp upload_error(error), do: "A photo couldn't be added (#{error})."

  attr :platform, :string, required: true
  attr :on, :boolean, required: true
  attr :reconnect?, :boolean, required: true
  attr :note, :string, required: true
  attr :preview?, :boolean, default: false
  slot :inner_block, doc: "what the platform gets, shown while it's on and there's a preview"

  defp switch(assigns) do
    assigns = assign(assigns, :name, Thoughts.platform_name(assigns.platform))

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
        <.toggle
          id={"toggle-#{@platform}"}
          platform={@platform}
          on={@on}
          disabled={@reconnect?}
        />
      </div>
      <div :if={@on and @preview?} class="border-t border-base-300 px-4 py-3">
        {render_slot(@inner_block)}
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :platform, :string, required: true
  attr :on, :boolean, required: true
  attr :disabled, :boolean, default: false

  # The switch that turns echoing to a platform on and off.
  defp toggle(assigns) do
    assigns = assign(assigns, :name, Thoughts.platform_name(assigns.platform))

    ~H"""
    <button
      id={@id}
      type="button"
      role="switch"
      aria-checked={to_string(@on)}
      aria-label={"Echo to #{@name}"}
      disabled={@disabled}
      phx-click="toggle"
      phx-value-platform={@platform}
      class={[
        "relative inline-flex h-7 w-12 flex-none cursor-pointer items-center rounded-full transition-colors duration-200 disabled:cursor-not-allowed disabled:opacity-40",
        if(@on, do: "bg-primary", else: "bg-base-300")
      ]}
    >
      <span class={[
        "inline-block size-5 rounded-full bg-white shadow transition-transform duration-200",
        if(@on, do: "translate-x-6", else: "translate-x-1")
      ]} />
    </button>
    """
  end

  attr :id, :string, required: true
  attr :platform, :string, required: true

  # A platform switched off in the review.
  defp echo_off(assigns) do
    assigns = assign(assigns, :name, Thoughts.platform_name(assigns.platform))

    ~H"""
    <p
      id={@id}
      class="rounded-box border border-dashed border-base-300 px-4 py-3 text-sm text-base-content/60"
    >
      Off. Nothing goes to {@name}.
    </p>
    """
  end

  # The Bluesky post the card goes with, counting from 1, as it's sent.
  defp card_post(thread, card), do: Text.Bluesky.card_index(thread, card.url) + 1

  attr :thought, Thought, required: true

  # The Thought this one follows up on, which the admin can let go of.
  defp following(assigns) do
    ~H"""
    <div
      id="following"
      class="flex items-start gap-3 rounded-box border border-base-300 bg-base-200/50 p-3 text-sm"
    >
      <.icon name="hero-arrow-turn-down-right" class="mt-0.5 size-4 shrink-0 text-primary" />
      <div class="min-w-0 flex-1">
        <p class="font-semibold">Following up on #{@thought.number}</p>
        <p class="line-clamp-2 whitespace-pre-line text-base-content/70">{@thought.body}</p>
      </div>
      <button
        id="clear-follows"
        type="button"
        phx-click="clear_follows"
        class="btn btn-ghost btn-xs btn-circle shrink-0 transition hover:bg-base-300"
        aria-label="Don't follow up; make it a new Thought"
        title="Make it a new Thought"
      >
        <.icon name="hero-x-mark" class="size-4" />
      </button>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :follows, Thought, required: true
  attr :reply?, :boolean, required: true
  attr :class, :string, default: nil

  # Whether a follow-up continues the earlier Thought's thread on Bluesky.
  defp reply_note(assigns) do
    ~H"""
    <p id={@id} class={["flex items-center gap-1.5 text-xs text-base-content/60", @class]}>
      <.icon name={if(@reply?, do: "hero-link", else: "hero-information-circle")} class="size-3.5" />
      <%= if @reply? do %>
        Replies to #{@follows.number}'s thread.
      <% else %>
        #{@follows.number} isn't on Bluesky, so this posts on its own.
      <% end %>
    </p>
    """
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

  attr :id, :string, required: true
  attr :platform, :string, required: true
  attr :rest, :global
  slot :title, required: true
  slot :action, doc: "beside the header, such as the platform's switch"
  slot :inner_block, required: true

  # One place in the review, under a header with its logo that folds it
  # away and back. Open to start with; the fold stays put across updates.
  defp review_section(assigns) do
    ~H"""
    <section id={@id} class="space-y-2" {@rest}>
      <div class="flex items-center gap-3">
        <h2 class="min-w-0 flex-1">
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
            class="group -ml-2 flex w-[calc(100%+0.5rem)] cursor-pointer items-center gap-2 rounded-field px-2 py-1.5 text-sm font-semibold transition-colors hover:bg-base-200"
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
        {render_slot(@action)}
      </div>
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
