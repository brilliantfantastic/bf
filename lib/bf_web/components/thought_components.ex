defmodule BrilliantFantasticWeb.ThoughtComponents do
  @moduledoc """
  How Thoughts look on the site.

  There are three views. The brilliant theme always uses Logbook. On the
  fantastic theme, the visitor picks one with `view_switcher/1`, and a cookie
  remembers it:

    * **Logbook**: a dated column. A chain of follow-ups is shown whole.
    * **Billboard**: full-width bands, with bigger type for shorter Thoughts.
      A follow-up stands alone and quotes the Thought it follows.
    * **Pinboard**: a wall of cards. A chain collapses into one stacked card.

  Pages render every view, and CSS shows the one that matches the
  `data-theme` and `data-thoughts-view` attributes on `<html>`. Those come
  from cookies, so the first render is already right, and switching is
  instant.
  """
  use BrilliantFantasticWeb, :html

  alias BrilliantFantastic.{Media, Thoughts}
  alias BrilliantFantastic.Thoughts.Text

  @doc """
  Renders each view in a wrapper that CSS shows or hides. Billboard and
  Pinboard are optional, for places that only have some views.
  """
  slot :logbook, required: true
  slot :billboard
  slot :pinboard

  def by_view(assigns) do
    ~H"""
    <div class="thoughts-view-logbook">{render_slot(@logbook)}</div>
    <div :if={@billboard != []} class="thoughts-view-billboard">{render_slot(@billboard)}</div>
    <div :if={@pinboard != []} class="thoughts-view-pinboard">{render_slot(@pinboard)}</div>
    """
  end

  @doc "The fantastic theme's buttons for picking a view. Hidden on brilliant."
  def view_switcher(assigns) do
    assigns =
      assign(assigns, :views, [
        {"logbook", "Logbook", "hero-bars-3-bottom-left"},
        {"billboard", "Large", "hero-rectangle-stack"},
        {"pinboard", "Grid", "hero-squares-2x2"}
      ])

    ~H"""
    <div
      id="thoughts-view-switcher"
      class="thoughts-view-switcher"
      role="group"
      aria-label="View"
      phx-update="ignore"
    >
      <button
        :for={{view, label, icon} <- @views}
        type="button"
        data-thoughts-view-button={view}
        aria-pressed="false"
        aria-label={label}
        title={label}
        phx-click={JS.dispatch("bf:thoughts-view", detail: %{view: view})}
      >
        <.icon name={icon} class="size-5" />
      </button>
    </div>
    """
  end

  # ── Logbook ─────────────────────────────────────────────────────

  attr :thoughts, :list, required: true

  def logbook_home(assigns) do
    ~H"""
    <section id="thoughts-home-logbook" class="thoughts logbook-home">
      <div>
        <h2 class="font-display">Thoughts</h2>
        <.link navigate={~p"/thoughts"} class="thought-more">All thoughts &rarr;</.link>
      </div>
      <ol>
        <li :for={t <- Enum.take(@thoughts, 3)}>
          <.link navigate={thought_path(t)} class="thought-meta">{day(t.published_at)}</.link>
          <div>
            <p class="thought-clamp">{excerpt(t)}</p>
            <img :for={image <- Enum.take(t.images, 1)} src={media_url(image.key)} alt={image.alt} />
            <img :if={t.images == [] && preview_image(t)} src={preview_image(t)} alt="" />
          </div>
        </li>
      </ol>
    </section>
    """
  end

  attr :chains, :list, required: true

  def logbook_stream(assigns) do
    ~H"""
    <section id="thoughts-logbook" class="thoughts logbook">
      <h1 class="font-display">Thoughts</h1>
      <article :for={chain <- @chains} class="logbook-row">
        <.link navigate={thought_path(List.last(chain))} class="logbook-date thought-meta">
          {day(List.last(chain).published_at)}
        </.link>
        <div class={[length(chain) > 1 && "logbook-chain"]}>
          <.logbook_entry :for={t <- chain} t={t} chained={length(chain) > 1} />
        </div>
      </article>
    </section>
    """
  end

  attr :thought, :map, required: true
  attr :chain, :list, required: true, doc: "the Thought's chain of follow-ups, oldest first"

  def logbook_show(assigns) do
    ~H"""
    <section id="thought-logbook" class="thoughts logbook logbook-show">
      <.link navigate={~p"/thoughts"} class="thought-more">&larr; All thoughts</.link>
      <div class={[length(@chain) > 1 && "logbook-chain"]}>
        <.logbook_entry
          :for={t <- @chain}
          t={t}
          chained={length(@chain) > 1}
          full
          current={t.number == @thought.number}
        />
      </div>
    </section>
    """
  end

  attr :t, :map, required: true
  attr :chained, :boolean, default: false
  attr :full, :boolean, default: false
  attr :current, :boolean, default: false

  defp logbook_entry(assigns) do
    assigns = assign(assigns, :cut, !assigns.full && long?(assigns.t))

    ~H"""
    <div class={["logbook-entry", @current && "is-current"]}>
      <.thought_body t={@t} class={[@cut && "thought-clamp-long"]} />
      <.link :if={@cut} navigate={thought_path(@t)} class="thought-more">Keep reading</.link>
      <.link_card t={@t} />
      <.quote_card t={@t} />
      <.thought_images t={@t} id={"logbook-photos-#{@t.number}"} />
      <.thought_video t={@t} />
      <p class="thought-meta thought-foot">
        <.link navigate={thought_path(@t)}>
          {if(@chained || @full, do: "#{day(@t.published_at)}, ")}{time(@t.published_at)}
        </.link>
        <span :if={@t.edited_at} title={"Edited #{day(@t.edited_at)}, #{time(@t.edited_at)}"}>
          Edited
        </span>
        <.echo_links t={@t} />
      </p>
    </div>
    """
  end

  # ── Billboard ───────────────────────────────────────────────────

  attr :thoughts, :list, required: true

  def billboard_home(assigns) do
    assigns = assign(assigns, :t, List.first(assigns.thoughts))

    ~H"""
    <section
      :if={@t}
      id="thoughts-home-billboard"
      class="thoughts billboard-band billboard-home billboard-tone-0"
    >
      <p class="thought-meta">Latest thought, {day(@t.published_at)}</p>
      <.link navigate={thought_path(@t)} class={["billboard-text font-display", size(@t)]}>
        {excerpt(@t)}
      </.link>
      <.link navigate={~p"/thoughts"} class="thought-more">More thoughts &rarr;</.link>
    </section>
    """
  end

  attr :thoughts, :list, required: true

  def billboard_stream(assigns) do
    ~H"""
    <section id="thoughts-billboard" class="thoughts billboard">
      <h1 class="sr-only">Thoughts</h1>
      <.billboard_band :for={{t, i} <- Enum.with_index(@thoughts)} t={t} tone={rem(i, 3)} />
    </section>
    """
  end

  attr :thought, :map, required: true
  attr :next, :map, default: nil, doc: "the Thought that follows up on this one"
  attr :newer, :map, default: nil
  attr :older, :map, default: nil

  def billboard_show(assigns) do
    ~H"""
    <section id="thought-billboard" class="thoughts billboard billboard-show">
      <.billboard_band t={@thought} tone={1} full />
      <.link :if={@next} navigate={thought_path(@next)} class="billboard-next billboard-tone-2">
        <span class="thought-meta">Then, on {day(@next.published_at)}</span>
        <span class="font-display">{excerpt(@next)}</span>
      </.link>
      <nav class="billboard-nav billboard-tone-0">
        <.link :if={@newer} navigate={thought_path(@newer)}>&larr; Newer</.link>
        <.link navigate={~p"/thoughts"}>All thoughts</.link>
        <.link :if={@older} navigate={thought_path(@older)}>Older &rarr;</.link>
      </nav>
    </section>
    """
  end

  attr :t, :map, required: true
  attr :tone, :integer, required: true
  attr :full, :boolean, default: false

  defp billboard_band(assigns) do
    assigns = assign(assigns, :before, loaded(assigns.t.follows))

    ~H"""
    <article class={[
      "billboard-band",
      "billboard-tone-#{@tone}",
      (@t.images != [] || @t.video) && "has-images"
    ]}>
      <.thought_images t={@t} id={"billboard-photos-#{@t.number}"} />
      <.thought_video t={@t} />
      <div>
        <.link :if={@before} navigate={thought_path(@before)} class="billboard-before">
          <span class="thought-meta">Following up on {day(@before.published_at)}</span>
          {excerpt(@before)}
        </.link>
        <.thought_body
          t={@t}
          class={["billboard-text", size(@t), size(@t) != "thought-size-s" && "font-display"]}
        />
        <.link_card t={@t} />
        <.quote_card t={@t} />
        <p class="thought-meta thought-foot">
          <.link navigate={thought_path(@t)}>{day(@t.published_at)}</.link>
          <span :if={@full && @t.edited_at}>Edited {day(@t.edited_at)}</span>
          <.echo_links :if={@full} t={@t} />
        </p>
      </div>
    </article>
    """
  end

  # ── Pinboard ────────────────────────────────────────────────────

  attr :chains, :list, required: true

  def pinboard_home(assigns) do
    ~H"""
    <section id="thoughts-home-pinboard" class="thoughts pinboard-home">
      <header>
        <h2 class="font-display">Thoughts</h2>
        <.link navigate={~p"/thoughts"} class="thought-more">See the whole wall &rarr;</.link>
      </header>
      <div class="pinboard-strip" tabindex="0" aria-label="Latest thoughts">
        <.pinboard_card :for={chain <- Enum.take(@chains, 6)} chain={chain} />
      </div>
    </section>
    """
  end

  attr :chains, :list, required: true

  def pinboard_stream(assigns) do
    ~H"""
    <section id="thoughts-pinboard" class="thoughts pinboard">
      <h1 class="font-display">Thoughts</h1>
      <div class="pinboard-wall">
        <.pinboard_card :for={chain <- @chains} chain={chain} />
      </div>
    </section>
    """
  end

  attr :thought, :map, required: true
  attr :chain, :list, required: true, doc: "the Thought's chain of follow-ups, oldest first"

  def pinboard_show(assigns) do
    ~H"""
    <section id="thought-pinboard" class="thoughts pinboard pinboard-show">
      <aside>
        <p class="pinboard-number font-display">{@thought.number}</p>
        <dl>
          <dt>Written</dt>
          <dd>{day(@thought.published_at)}, {time(@thought.published_at)}</dd>
          <dt :if={@thought.edited_at}>Edited</dt>
          <dd :if={@thought.edited_at}>
            {day(@thought.edited_at)}, {time(@thought.edited_at)}
          </dd>
          <dt :if={@thought.echoes != []}>Also on</dt>
          <dd :if={@thought.echoes != []}><.echo_links t={@thought} /></dd>
        </dl>
        <nav :if={length(@chain) > 1} aria-label="Follow-ups">
          <p class="thought-meta">In this chain</p>
          <ol>
            <li :for={t <- @chain} class={[t.number == @thought.number && "is-current"]}>
              <.link navigate={thought_path(t)}>{excerpt(t)}</.link>
            </li>
          </ol>
        </nav>
        <.link navigate={~p"/thoughts"} class="thought-more">&larr; Back to the wall</.link>
      </aside>
      <article>
        <.thought_images t={@thought} id={"pinboard-photos-#{@thought.number}"} />
        <.thought_video t={@thought} />
        <.thought_body t={@thought} class={size(@thought)} />
        <.link_card t={@thought} />
        <.quote_card t={@thought} />
      </article>
    </section>
    """
  end

  attr :chain, :list, required: true

  defp pinboard_card(assigns) do
    assigns = assign(assigns, t: List.last(assigns.chain), count: length(assigns.chain))

    ~H"""
    <.link
      navigate={thought_path(@t)}
      class={[
        "pinboard-card",
        size(@t),
        (@t.images != [] || preview_image(@t)) && "has-images",
        @count > 1 && "is-stack"
      ]}
    >
      <img :for={image <- Enum.take(@t.images, 1)} src={media_url(image.key)} alt={image.alt} />
      <span :if={@t.video} class="pinboard-video">
        <img src={media_url(@t.video.poster_key)} alt={@t.video.alt} />
        <.icon name="hero-play-solid" class="size-6" />
      </span>
      <img :if={@t.images == [] && !@t.video && card_image(@t)} src={card_image(@t)} alt="" />
      <img
        :if={@t.images == [] && !@t.video && !card_image(@t) && quote_image(@t)}
        src={quote_image(@t)}
        alt={@t.quote.image_alt}
      />
      <span :if={text(@t) != ""} class="pinboard-text">{plain_text(text(@t))}</span>
      <span :if={@t.quote} class="pinboard-link">
        <span>Quoting {@t.quote.name}</span>
        <span class="pinboard-quote">{first_line(@t.quote.text)}</span>
      </span>
      <span :if={@t.link_card} class="pinboard-link">
        <span>{site(@t.link_card.url)}</span>
        {@t.link_card.title}
      </span>
      <span class="thought-meta pinboard-foot">
        <span>{day(@t.published_at)}</span>
        <span :if={length(@t.images) > 1}>{length(@t.images)} photos</span>
        <span :if={@t.video}>Video</span>
        <span :if={@count > 1}>{@count} in this chain</span>
      </span>
    </.link>
    """
  end

  # ── Shared pieces ───────────────────────────────────────────────

  @doc """
  A Thought's text as written, with each `---` line drawn as a faint
  dashed rule: the parts are one Thought, which Bluesky splits into posts.
  For places that show the text plain, with line breaks kept by the
  container's `whitespace-pre-line`.
  """
  attr :text, :string, required: true

  def thought_parts(assigns) do
    assigns = assign(assigns, :parts, parts(assigns.text))

    ~H"""
    <span :for={{part, index} <- Enum.with_index(@parts)} phx-no-format><span
        :if={index > 0}
        class="thought-break"
        role="separator"
      ></span>{part}</span>
    """
  end

  defp parts(text) do
    text
    |> Text.sections()
    |> Enum.map(&String.trim(&1, "\n"))
    |> Enum.reject(&(String.trim(&1) == ""))
  end

  attr :t, :map, required: true
  attr :class, :any, default: nil

  defp thought_body(assigns) do
    ~H"""
    <div :if={text(@t) != ""} class={["thought-body", @class]}>
      <%= for {paragraphs, index} <- Enum.with_index(sections(text(@t))) do %>
        <hr :if={index > 0} class="thought-break" />
        <p :for={paragraph <- paragraphs}>
          <%= for part <- linkify(paragraph) do %>
            <%= case part do %>
              <% {:link, url} -> %>
                <a href={url} {link_attrs(url)}>{site(url)}<.new_tab_note url={url} /></a>
              <% text -> %>
                {text}
            <% end %>
          <% end %>
        </p>
      <% end %>
    </div>
    """
  end

  attr :t, :map, required: true
  attr :id, :string, required: true, doc: "unique per view, as pages render every view"

  # Each photo opens full size in the viewer (see `thought_viewer/1`).
  #
  # Two or more photos are a flip-through stack, like Cover Flow: a
  # scroll-snap strip with the first photo in front. The hook angles the
  # neighbours, runs the buttons and arrow keys, and keeps the count. A click
  # on a side photo brings it to the front instead of opening the viewer.
  # Without JS it's a plain swipeable strip.
  defp thought_images(assigns) do
    assigns = assign(assigns, :count, length(assigns.t.images))

    ~H"""
    <div :if={@count == 1} class="thought-images thought-images-1">
      <.thought_zoom :for={image <- @t.images} t={@t} image={image} />
    </div>
    <div
      :if={@count > 1}
      id={@id}
      class="thought-images thought-flow"
      role="region"
      aria-roledescription="carousel"
      aria-label={"#{@count} photos"}
      phx-hook=".ThoughtFlow"
      phx-update="ignore"
    >
      <div class="thought-flow-track" data-flow-track>
        <div
          :for={{image, i} <- Enum.with_index(@t.images)}
          id={"#{@id}-#{i}"}
          class="thought-flow-slide"
          role="group"
          aria-roledescription="slide"
          aria-label={"Photo #{i + 1} of #{@count}"}
          aria-current={i == 0 && "true"}
          data-flow-slide
        >
          <.thought_zoom t={@t} image={image} />
        </div>
      </div>
      <div class="thought-flow-controls">
        <button
          type="button"
          id={"#{@id}-prev"}
          class="thought-flow-prev"
          aria-label="Previous photo"
          aria-controls={@id}
          aria-disabled="true"
          data-flow-prev
        >
          <.icon name="hero-chevron-left" class="size-5" />
        </button>
        <p id={"#{@id}-count"} class="thought-flow-count thought-meta" aria-live="polite">
          <span data-flow-current>1</span> / {@count}
        </p>
        <button
          type="button"
          id={"#{@id}-next"}
          class="thought-flow-next"
          aria-label="Next photo"
          aria-controls={@id}
          data-flow-next
        >
          <.icon name="hero-chevron-right" class="size-5" />
        </button>
      </div>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".ThoughtFlow">
      export default {
        mounted() {
          this.track = this.el.querySelector("[data-flow-track]");
          this.slides = [...this.el.querySelectorAll("[data-flow-slide]")];
          this.current = this.el.querySelector("[data-flow-current]");
          this.prev = this.el.querySelector("[data-flow-prev]");
          this.next = this.el.querySelector("[data-flow-next]");
          this.active = -1;

          // Swipes and trackpad scrolls move the strip natively. Follow them.
          this.track.addEventListener("scroll", () => {
            cancelAnimationFrame(this.frame);
            this.frame = requestAnimationFrame(() => this.setActive(this.nearest()));
          }, { passive: true });

          // Captured, so a side photo flips to the front before the viewer
          // sees the click. The photo in front opens the viewer as usual.
          this.el.addEventListener("click", (e) => {
            const slide = e.target.closest("[data-flow-slide]");
            if (slide && this.slides.indexOf(slide) !== this.active) {
              e.preventDefault();
              e.stopPropagation();
              this.go(this.slides.indexOf(slide));
            }
            if (e.target.closest("[data-flow-prev]")) this.go(this.active - 1);
            if (e.target.closest("[data-flow-next]")) this.go(this.active + 1);
          }, true);

          this.el.addEventListener("keydown", (e) => {
            const by = { ArrowLeft: -1, ArrowRight: 1 }[e.key];
            if (!by) return;
            e.preventDefault();
            const onSlide = e.target.closest("[data-flow-slide]");
            this.go(this.active + by);
            if (onSlide) this.focusActive();
          });

          // Tabbing to a side photo brings it to the front, so Enter opens
          // the photo that has focus. Clicks are handled above.
          this.el.addEventListener("focusin", (e) => {
            const slide = e.target.closest("[data-flow-slide]");
            if (slide && e.target.matches(":focus-visible")) this.go(this.slides.indexOf(slide));
          });

          this.el.dataset.flowReady = "";
          this.setActive(0);
        },

        destroyed() {
          cancelAnimationFrame(this.frame);
        },

        nearest() {
          const middle = this.track.scrollLeft + this.track.clientWidth / 2;
          let best = 0;
          this.slides.forEach((slide, i) => {
            const distance = (s) => Math.abs(s.offsetLeft + s.offsetWidth / 2 - middle);
            if (distance(slide) < distance(this.slides[best])) best = i;
          });
          return best;
        },

        go(index) {
          const i = Math.max(0, Math.min(this.slides.length - 1, index));
          const slide = this.slides[i];
          const left = slide.offsetLeft - (this.track.clientWidth - slide.offsetWidth) / 2;
          this.track.scrollTo({ left });
          this.setActive(i);
        },

        focusActive() {
          this.slides[this.active].querySelector("button").focus({ preventScroll: true });
        },

        // CSS angles each photo by its distance from the front one.
        setActive(i) {
          if (i === this.active) return;
          this.active = i;
          this.slides.forEach((slide, n) => {
            slide.dataset.offset = Math.max(-2, Math.min(2, n - i));
            if (n === i) slide.setAttribute("aria-current", "true");
            else slide.removeAttribute("aria-current");
          });
          this.current.textContent = i + 1;
          this.prev.setAttribute("aria-disabled", String(i === 0));
          this.next.setAttribute("aria-disabled", String(i === this.slides.length - 1));
        }
      };
    </script>
    """
  end

  attr :t, :map, required: true
  attr :image, :map, required: true

  defp thought_zoom(assigns) do
    ~H"""
    <button
      type="button"
      class="thought-zoom"
      data-viewer-group={@t.number}
      data-viewer-type="image"
      data-viewer-src={media_url(@image.key)}
      data-viewer-alt={@image.alt}
      aria-label={"Open photo full size: #{@image.alt}"}
    >
      <img src={media_url(@image.key)} alt={@image.alt} />
    </button>
    """
  end

  attr :t, :map, required: true

  # Plays inline. Nothing loads until it's played, apart from the poster.
  # Plays inline, and the corner button opens it full size in the viewer.
  defp thought_video(assigns) do
    ~H"""
    <div :if={@t.video} class="thought-video">
      <video
        src={media_url(@t.video.key)}
        poster={media_url(@t.video.poster_key)}
        aria-label={@t.video.alt}
        controls
        playsinline
        preload="none"
      >
      </video>
      <button
        type="button"
        class="thought-video-expand"
        data-viewer-group={@t.number}
        data-viewer-type="video"
        data-viewer-src={media_url(@t.video.key)}
        data-viewer-poster={media_url(@t.video.poster_key)}
        data-viewer-alt={@t.video.alt}
        aria-label="Open video full size"
      >
        <.icon name="hero-arrows-pointing-out" class="size-5" />
      </button>
    </div>
    """
  end

  @doc """
  The full-size viewer for a Thought's photos and video, like Bluesky's.

  Render it once on a page. Clicking any `[data-viewer-src]` button opens it.
  Arrow keys and the side buttons move between photos of the same Thought,
  and Esc, the close button or a click outside the photo closes it.
  """
  def thought_viewer(assigns) do
    ~H"""
    <dialog
      id="thought-viewer"
      class="thought-viewer"
      phx-hook=".ThoughtViewer"
      phx-update="ignore"
      aria-label="Photo viewer"
    >
      <button type="button" class="thought-viewer-close" data-close aria-label="Close">
        <.icon name="hero-x-mark" class="size-6" />
      </button>
      <button type="button" class="thought-viewer-prev" data-prev aria-label="Previous photo">
        <.icon name="hero-chevron-left" class="size-6" />
      </button>
      <figure>
        <img data-image alt="" />
        <video data-video controls playsinline></video>
        <figcaption data-caption></figcaption>
      </figure>
      <button type="button" class="thought-viewer-next" data-next aria-label="Next photo">
        <.icon name="hero-chevron-right" class="size-6" />
      </button>
    </dialog>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".ThoughtViewer">
      // Placeholder alt text from Bluesky imports isn't worth a caption.
      const PLACEHOLDERS = ["Photo posted to Bluesky", "Video posted to Bluesky"];

      export default {
        mounted() {
          this.image = this.el.querySelector("[data-image]");
          this.video = this.el.querySelector("[data-video]");
          this.caption = this.el.querySelector("[data-caption]");

          this.onClick = (e) => {
            const trigger = e.target.closest("[data-viewer-src]");
            if (trigger) this.open(trigger);
          };
          document.addEventListener("click", this.onClick);

          this.el.addEventListener("click", (e) => {
            if (e.target.closest("[data-close]") || e.target === this.el) this.el.close();
            if (e.target.closest("[data-prev]")) this.step(-1);
            if (e.target.closest("[data-next]")) this.step(1);
          });
          this.el.addEventListener("keydown", (e) => {
            if (e.key === "ArrowLeft") this.step(-1);
            if (e.key === "ArrowRight") this.step(1);
          });
          this.el.addEventListener("close", () => {
            this.video.pause();
            this.video.removeAttribute("src");
            this.video.load();
            document.documentElement.classList.remove("thought-viewer-open");
          });
        },

        destroyed() {
          document.removeEventListener("click", this.onClick);
        },

        open(trigger) {
          // Pages render a second, hidden look for the fantastic theme, so
          // only count photos that are on screen.
          this.items = [...document.querySelectorAll(
            `[data-viewer-group="${trigger.dataset.viewerGroup}"]`
          )].filter((el) => el.offsetParent !== null);
          this.index = Math.max(this.items.indexOf(trigger), 0);
          this.show();
          document.documentElement.classList.add("thought-viewer-open");
          if (!this.el.open) this.el.showModal();

          // A video opened from the page carries on from where it was.
          const inline = trigger.closest(".thought-video")?.querySelector("video");
          if (inline && trigger.dataset.viewerType === "video") {
            this.video.currentTime = inline.currentTime;
            if (!inline.paused) { inline.pause(); this.video.play(); }
          }
        },

        step(by) {
          if (!this.items || this.items.length < 2) return;
          this.index = (this.index + by + this.items.length) % this.items.length;
          this.show();
        },

        show() {
          const item = this.items[this.index].dataset;
          const isVideo = item.viewerType === "video";
          const alt = item.viewerAlt || "";

          this.image.hidden = isVideo;
          this.video.hidden = !isVideo;
          if (isVideo) {
            this.image.removeAttribute("src");
            this.video.src = item.viewerSrc;
            this.video.poster = item.viewerPoster || "";
            this.video.setAttribute("aria-label", alt);
          } else {
            this.video.pause();
            this.image.src = item.viewerSrc;
            this.image.alt = alt;
          }
          this.caption.textContent = PLACEHOLDERS.includes(alt) ? "" : alt;
          this.el.classList.toggle("has-many", this.items.length > 1);
        }
      };
    </script>
    """
  end

  attr :t, :map, required: true

  # The preview of a link in a Thought, made from the linked page's Open
  # Graph tags. Laid out like Bluesky's: image, title, description, site.
  defp link_card(assigns) do
    ~H"""
    <a :if={@t.link_card} href={@t.link_card.url} class="link-card" {link_attrs(@t.link_card.url)}>
      <img :if={card_image(@t)} src={card_image(@t)} alt="" />
      <span class="link-card-text">
        <span :if={@t.link_card.title != ""} class="link-card-title">{@t.link_card.title}</span>
        <span :if={@t.link_card.description != ""} class="link-card-description">
          {@t.link_card.description}
        </span>
        <span class="link-card-site">
          <.icon name="hero-globe-alt" class="size-4" />{site(@t.link_card.url)}
          <.new_tab_note url={@t.link_card.url} />
        </span>
      </span>
    </a>
    """
  end

  attr :t, :map, required: true

  # The Bluesky post a quote post quotes, laid out like Bluesky's quote card.
  # The whole card links to the post, so its own links show as site names.
  defp quote_card(assigns) do
    ~H"""
    <a :if={@t.quote} href={@t.quote.url} class="quote-card" {link_attrs(@t.quote.url)}>
      <.new_tab_note url={@t.quote.url} />
      <span class="quote-card-author">
        <img :if={@t.quote.avatar_key} src={media_url(@t.quote.avatar_key)} alt="" />
        <strong>{@t.quote.name}</strong>
        <span>@{@t.quote.handle} · {day(@t.quote.published_at)}</span>
      </span>
      <span :if={@t.quote.text != ""} class="quote-card-text">{plain_text(@t.quote.text)}</span>
      <span :if={quote_image(@t)} class="quote-card-image">
        <img src={quote_image(@t)} alt={@t.quote.image_alt} />
        <.icon :if={@t.quote.video} name="hero-play-solid" class="size-8" />
      </span>
    </a>
    """
  end

  attr :url, :string, required: true

  defp new_tab_note(assigns) do
    ~H"""
    <span :if={external?(@url)} class="sr-only">(opens in a new tab)</span>
    """
  end

  attr :t, :map, required: true

  defp echo_links(assigns) do
    ~H"""
    <a :for={echo <- @t.echoes} href={echo.url} class="thought-echo" {link_attrs(echo.url)}>
      {Thoughts.platform_name(echo.platform)} <span aria-hidden="true">&#8599;</span>
      <.new_tab_note url={echo.url} />
    </a>
    """
  end

  @doc """
  A Thought as plain HTML for feed readers: no classes, scripts or viewer,
  and every address absolute. Used by the Thoughts feed.
  """
  attr :t, :map, required: true

  def feed_content(assigns) do
    ~H"""
    <p :for={paragraph <- paragraphs(text(@t))}>
      <%= for part <- linkify(paragraph) do %>
        <%= case part do %>
          <% {:link, url} -> %>
            <a href={url}>{site(url)}</a>
          <% text -> %>
            {text}
        <% end %>
      <% end %>
    </p>
    <p :for={image <- @t.images}><img src={media_url(image.key)} alt={image.alt} /></p>
    <p :if={@t.video}>
      <video src={media_url(@t.video.key)} poster={media_url(@t.video.poster_key)} controls>
        <a href={media_url(@t.video.key)}>{@t.video.alt || "Watch the video"}</a>
      </video>
    </p>
    <p :if={@t.link_card}>
      <a href={@t.link_card.url}>{link_card_label(@t.link_card)}</a>
    </p>
    <blockquote :if={@t.quote}>
      <p>{plain_text(@t.quote.text)}</p>
      <p>
        <a href={@t.quote.url}>{@t.quote.name} (@{@t.quote.handle})</a>
      </p>
    </blockquote>
    """
  end

  defp link_card_label(%{title: title}) when title not in [nil, ""], do: title
  defp link_card_label(%{url: url}), do: site(url)

  # ── Helpers ─────────────────────────────────────────────────────

  @doc "The permanent address of a Thought."
  def thought_path(thought), do: ~p"/thoughts/#{thought.number}"

  @doc "A one-line stand-in for a Thought, for titles, quotes and lists."
  def excerpt(thought) do
    case {text(thought), thought.link_card} do
      {"", %{title: title}} when title != "" -> title
      {"", %{}} -> "Link from #{day(thought.published_at)}"
      {"", _} when thought.quote != nil -> "Quoting #{thought.quote.name}"
      {"", _} when thought.video != nil -> "Video from #{day(thought.published_at)}"
      {"", _} -> "Photo from #{day(thought.published_at)}"
      {text, _} -> first_line(text)
    end
  end

  defp first_line(text) do
    line = text |> plain_text() |> String.split("\n", parts: 2) |> hd()
    if String.length(line) > 110, do: String.slice(line, 0, 107) <> "...", else: line
  end

  # A Thought's text to show. When the text ends with the link its card
  # previews, the card stands in for that link.
  defp text(%{link_card: %{url: card_url}, body: body}),
    do: Text.without_card_link(body, card_url)

  defp text(%{body: body}), do: body

  # For places that can't hold links: each link becomes its site's name.
  defp plain_text(body) do
    Enum.map_join(linkify(body), fn
      {:link, url} -> site(url)
      text -> text
    end)
  end

  defp site(url), do: Text.site(url)

  # Links off the site open in a new tab. Links to bf.lol stay in this one.
  defp link_attrs(url) do
    if external?(url), do: [target: "_blank", rel: "noopener noreferrer"], else: []
  end

  defp external?(url) do
    host = URI.parse(url).host
    host not in [nil, "bf.lol", "www.bf.lol", BrilliantFantasticWeb.Endpoint.host()]
  end

  defp card_image(%{link_card: %{image_key: key}}), do: media_url(key)
  defp card_image(_), do: nil

  defp quote_image(%{quote: %{image_key: key}}), do: media_url(key)
  defp quote_image(_), do: nil

  defp preview_image(%{video: %{poster_key: key}}), do: media_url(key)
  defp preview_image(t), do: card_image(t) || quote_image(t)

  defp media_url(key), do: Media.url(key)

  defp loaded(%Ecto.Association.NotLoaded{}), do: nil
  defp loaded(value), do: value

  defp paragraphs(body), do: Text.paragraphs(body)

  # The paragraphs of each part between `---` lines, leaving out empty parts.
  defp sections(body),
    do: body |> Text.sections() |> Enum.map(&Text.paragraphs/1) |> Enum.reject(&(&1 == []))

  defp linkify(text), do: Text.linkify(text)

  defp day(at), do: Calendar.strftime(at, "%b %-d, %Y")
  defp time(at), do: Calendar.strftime(at, "%-I:%M %p")
  defp long?(t), do: String.length(text(t)) > 500

  defp size(t) do
    case String.length(text(t)) do
      n when n <= 40 -> "thought-size-xl"
      n when n <= 110 -> "thought-size-l"
      n when n <= 300 -> "thought-size-m"
      _ -> "thought-size-s"
    end
  end
end
