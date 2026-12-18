defmodule BrilliantFantasticWeb.Prototype.Thoughts do
  @moduledoc """
  PROTOTYPE, throwaway. How should Thoughts look on the site? (BF-196)

  Three variants, switchable with `?variant=a|b|c`, in three places:
  the home page, `/prototype/thoughts` and `/prototype/thoughts/:n`.

    * A, Logbook: a dated column. Chains are shown whole.
    * B, Billboard: full-width bands, type sized by length. Follow-ups stand alone.
    * C, Pinboard: mixed cards. Chains collapse into a stack.
  """
  use BrilliantFantasticWeb, :html

  alias BrilliantFantasticWeb.Prototype.ThoughtsData, as: Data

  @names %{"a" => "Logbook", "b" => "Billboard", "c" => "Pinboard"}

  def variant(params) do
    case params["variant"] do
      v when v in ~w(a b c) -> v
      _ -> "a"
    end
  end

  # ── Home ────────────────────────────────────────────────────────

  attr :variant, :string, required: true

  def home(%{variant: "a"} = assigns) do
    assigns = assign(assigns, :thoughts, Enum.take(Data.all(), 3))

    ~H"""
    <section id="thoughts-home" class="tp tp-a-home">
      <div>
        <h2 class="font-display">Thoughts</h2>
        <.link navigate={index_path("a")} class="tp-more">All thoughts &rarr;</.link>
      </div>
      <ol>
        <li :for={t <- @thoughts}>
          <.link navigate={thought_path(t, "a")} class="tp-meta">{day(t.at)}</.link>
          <div>
            <p class="tp-clamp">{excerpt(t)}</p>
            <img :for={{src, alt} <- Enum.take(t.images, 1)} src={src} alt={alt} />
          </div>
        </li>
      </ol>
    </section>
    """
  end

  def home(%{variant: "b"} = assigns) do
    assigns = assign(assigns, :t, hd(Data.all()))

    ~H"""
    <section id="thoughts-home" class="tp tp-b-band tp-b-home tp-tone-0">
      <p class="tp-meta">Latest thought, {day(@t.at)}</p>
      <.link navigate={thought_path(@t, "b")} class={["tp-b-text font-display", size(@t)]}>
        {@t.text}
      </.link>
      <.link navigate={index_path("b")} class="tp-more">More thoughts &rarr;</.link>
    </section>
    """
  end

  def home(%{variant: "c"} = assigns) do
    assigns = assign(assigns, :chains, Enum.take(Data.chains(), 6))

    ~H"""
    <section id="thoughts-home" class="tp tp-c-home">
      <header>
        <h2 class="font-display">Thoughts</h2>
        <.link navigate={index_path("c")} class="tp-more">See the whole wall &rarr;</.link>
      </header>
      <div class="tp-c-strip" tabindex="0" aria-label="Latest thoughts">
        <.card :for={chain <- @chains} chain={chain} />
      </div>
    </section>
    """
  end

  # ── Stream ──────────────────────────────────────────────────────

  attr :variant, :string, required: true

  def index(%{variant: "a"} = assigns) do
    assigns = assign(assigns, :chains, Data.chains())

    ~H"""
    <main class="tp tp-a">
      <h1 class="font-display">Thoughts</h1>
      <article :for={chain <- @chains} class="tp-a-row">
        <p class="tp-a-date tp-meta">{day(List.last(chain).at)}</p>
        <div class={["tp-a-chain", length(chain) > 1 && "is-chain"]}>
          <.entry :for={t <- chain} t={t} chained={length(chain) > 1} />
        </div>
      </article>
      <.link navigate={index_path("a")} class="tp-more">Older thoughts &rarr;</.link>
    </main>
    """
  end

  def index(%{variant: "b"} = assigns) do
    assigns = assign(assigns, :thoughts, Enum.with_index(Data.all()))

    ~H"""
    <main class="tp tp-b">
      <h1 class="sr-only">Thoughts</h1>
      <.band :for={{t, i} <- @thoughts} t={t} tone={rem(i, 3)} />
    </main>
    """
  end

  def index(%{variant: "c"} = assigns) do
    assigns = assign(assigns, :chains, Data.chains())

    ~H"""
    <main class="tp tp-c">
      <h1 class="font-display">Thoughts</h1>
      <div class="tp-c-wall">
        <.card :for={chain <- @chains} chain={chain} />
      </div>
    </main>
    """
  end

  # ── One Thought ─────────────────────────────────────────────────

  attr :variant, :string, required: true
  attr :t, :map, required: true

  def show(%{variant: "a"} = assigns) do
    assigns = assign(assigns, :chain, Data.chain(assigns.t))

    ~H"""
    <main class="tp tp-a tp-a-show">
      <.link navigate={index_path("a")} class="tp-more">&larr; All thoughts</.link>
      <div class={["tp-a-chain", length(@chain) > 1 && "is-chain"]}>
        <.entry
          :for={t <- @chain}
          t={t}
          chained={length(@chain) > 1}
          full
          current={t.n == @t.n}
        />
      </div>
    </main>
    """
  end

  def show(%{variant: "b"} = assigns) do
    assigns =
      assign(assigns,
        next: Enum.find(Data.all(), &(&1.follows == assigns.t.n)),
        newer: Data.newer(assigns.t),
        older: Data.older(assigns.t)
      )

    ~H"""
    <main class="tp tp-b tp-b-show">
      <.band t={@t} tone={1} full />
      <.link :if={@next} navigate={thought_path(@next, "b")} class="tp-b-next tp-tone-2">
        <span class="tp-meta">Then, on {day(@next.at)}</span>
        <span class="font-display">{excerpt(@next)}</span>
      </.link>
      <nav class="tp-b-nav tp-tone-0">
        <.link :if={@newer} navigate={thought_path(@newer, "b")}>&larr; Newer</.link>
        <.link navigate={index_path("b")}>All thoughts</.link>
        <.link :if={@older} navigate={thought_path(@older, "b")}>Older &rarr;</.link>
      </nav>
    </main>
    """
  end

  def show(%{variant: "c"} = assigns) do
    assigns = assign(assigns, :chain, Data.chain(assigns.t))

    ~H"""
    <main class="tp tp-c tp-c-show">
      <aside>
        <p class="tp-c-number font-display">{@t.n}</p>
        <dl>
          <dt>Written</dt>
          <dd>{day(@t.at)}, {time(@t.at)}</dd>
          <dt :if={@t.edited}>Edited</dt>
          <dd :if={@t.edited}>{day(@t.edited)}, {time(@t.edited)}</dd>
          <dt :if={@t.echoes != []}>Also on</dt>
          <dd :if={@t.echoes != []}><.echoes t={@t} /></dd>
        </dl>
        <nav :if={length(@chain) > 1} aria-label="Follow-ups">
          <p class="tp-meta">In this chain</p>
          <ol>
            <li :for={t <- @chain} class={t.n == @t.n && "is-current"}>
              <.link navigate={thought_path(t, "c")}>{excerpt(t)}</.link>
            </li>
          </ol>
        </nav>
        <.link navigate={index_path("c")} class="tp-more">&larr; Back to the wall</.link>
      </aside>
      <article>
        <.images t={@t} />
        <.body t={@t} class={size(@t)} />
      </article>
    </main>
    """
  end

  # ── Variant A pieces ────────────────────────────────────────────

  attr :t, :map, required: true
  attr :chained, :boolean, default: false
  attr :full, :boolean, default: false
  attr :current, :boolean, default: false

  defp entry(assigns) do
    ~H"""
    <div class={["tp-a-entry", @current && "is-current"]}>
      <.body t={@t} class={[!@full && long?(@t) && "tp-clamp-long"]} />
      <.link :if={!@full && long?(@t)} navigate={thought_path(@t, "a")} class="tp-more">
        Keep reading
      </.link>
      <.images t={@t} />
      <p class="tp-meta tp-a-foot">
        <.link navigate={thought_path(@t, "a")}>
          {if(@chained || @full, do: "#{day(@t.at)}, ")}{time(@t.at)}
        </.link>
        <span :if={@t.edited} title={"#{day(@t.edited)}, #{time(@t.edited)}"}>Edited</span>
        <.echoes t={@t} />
      </p>
    </div>
    """
  end

  # ── Variant B pieces ────────────────────────────────────────────

  attr :t, :map, required: true
  attr :tone, :integer, required: true
  attr :full, :boolean, default: false

  defp band(assigns) do
    assigns = assign(assigns, :before, assigns.t.follows && Data.get(assigns.t.follows))

    ~H"""
    <article class={["tp-b-band", "tp-tone-#{@tone}", @t.images != [] && "has-images"]}>
      <.images t={@t} />
      <div class="tp-b-copy">
        <.link :if={@before} navigate={thought_path(@before, "b")} class="tp-b-before">
          <span class="tp-meta">Following up on {day(@before.at)}</span>
          {excerpt(@before)}
        </.link>
        <.body t={@t} class={["tp-b-text", size(@t), size(@t) != "tp-size-s" && "font-display"]} />
        <p class="tp-meta tp-a-foot">
          <.link navigate={thought_path(@t, "b")}>{day(@t.at)}</.link>
          <span :if={@full && @t.edited}>Edited {day(@t.edited)}</span>
          <.echoes :if={@full} t={@t} />
        </p>
      </div>
    </article>
    """
  end

  # ── Variant C pieces ────────────────────────────────────────────

  attr :chain, :list, required: true

  defp card(assigns) do
    t = List.last(assigns.chain)
    assigns = assign(assigns, t: t, count: length(assigns.chain))

    ~H"""
    <.link
      navigate={thought_path(@t, "c")}
      class={[
        "tp-c-card",
        size(@t),
        @t.images != [] && "has-images",
        @count > 1 && "is-stack"
      ]}
    >
      <img :for={{src, alt} <- Enum.take(@t.images, 1)} src={src} alt={alt} />
      <span :if={@t.text != ""} class="tp-c-text">{@t.text}</span>
      <span class="tp-meta tp-c-foot">
        <span>{day(@t.at)}</span>
        <span :if={length(@t.images) > 1}>{length(@t.images)} photos</span>
        <span :if={@count > 1}>{@count} in this chain</span>
      </span>
    </.link>
    """
  end

  # ── Shared bits ─────────────────────────────────────────────────

  attr :t, :map, required: true
  attr :class, :any, default: nil

  defp body(assigns) do
    ~H"""
    <div :if={@t.text != ""} class={["tp-body", @class]}>
      <p :for={para <- String.split(@t.text, "\n\n", trim: true)}>
        <%= for part <- Regex.split(~r{https?://\S+}, para, include_captures: true) do %>
          <%= if String.starts_with?(part, "http") do %>
            <a href={part}>{URI.parse(part).host}</a>
          <% else %>
            {part}
          <% end %>
        <% end %>
      </p>
    </div>
    """
  end

  attr :t, :map, required: true

  defp images(assigns) do
    ~H"""
    <div :if={@t.images != []} class={["tp-images", "tp-images-#{length(@t.images)}"]}>
      <img :for={{src, alt} <- @t.images} src={src} alt={alt} />
    </div>
    """
  end

  attr :t, :map, required: true

  defp echoes(assigns) do
    ~H"""
    <a :for={{name, url} <- @t.echoes} href={url} class="tp-echo">{name} &#8599;</a>
    """
  end

  # ── Switcher ────────────────────────────────────────────────────

  attr :variant, :string, required: true
  attr :place, :any, required: true, doc: ":home, :index or a Thought number"

  def switcher(assigns) do
    assigns =
      assign(assigns,
        name: @names[assigns.variant],
        prev: %{"a" => "c", "b" => "a", "c" => "b"}[assigns.variant],
        next: %{"a" => "b", "b" => "c", "c" => "a"}[assigns.variant],
        places: [
          {:home, "Home"},
          {:index, "Stream"},
          {48, "Short"},
          {44, "Long"},
          {41, "Photos"},
          {39, "Photo only"},
          {45, "Follow-up"}
        ]
      )

    ~H"""
    <div
      :if={Application.get_env(:bf, :dev_routes)}
      id="tp-switcher"
      phx-hook=".TpSwitcher"
      popover="manual"
    >
      <div>
        <.link navigate={place_path(@place, @prev)} data-prev aria-label="Previous variant">
          &larr;
        </.link>
        <strong>{String.upcase(@variant)} ({@name})</strong>
        <.link navigate={place_path(@place, @next)} data-next aria-label="Next variant">&rarr;</.link>
      </div>
      <nav>
        <.link
          :for={{place, label} <- @places}
          navigate={place_path(place, @variant)}
          class={place == @place && "is-current"}
        >
          {label}
        </.link>
      </nav>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".TpSwitcher">
        export default {
          mounted() {
            this.el.showPopover(); // top layer, so the footer cannot cover it
            this.onKey = (e) => {
              if (e.target.closest("input, textarea, [contenteditable], .tp-c-strip")) return;
              if (e.metaKey || e.ctrlKey || e.altKey) return;
              if (e.key === "ArrowLeft") this.el.querySelector("[data-prev]").click();
              if (e.key === "ArrowRight") this.el.querySelector("[data-next]").click();
            };
            window.addEventListener("keydown", this.onKey);
          },
          destroyed() { window.removeEventListener("keydown", this.onKey); }
        }
      </script>
    </div>
    """
  end

  defp place_path(:home, v), do: "/?variant=#{v}#thoughts-home"
  defp place_path(:index, v), do: index_path(v)
  defp place_path(n, v), do: thought_path(%{n: n}, v)

  defp index_path(v), do: ~p"/prototype/thoughts?#{%{variant: v}}"
  defp thought_path(t, v), do: ~p"/prototype/thoughts/#{t.n}?#{%{variant: v}}"

  def excerpt(%{text: ""} = t), do: "Photo from #{day(t.at)}"

  def excerpt(t) do
    line = t.text |> String.split("\n") |> hd()
    if String.length(line) > 110, do: String.slice(line, 0, 107) <> "...", else: line
  end

  defp day(at), do: Calendar.strftime(at, "%b %-d, %Y")
  defp time(at), do: Calendar.strftime(at, "%-I:%M %p")
  defp long?(t), do: String.length(t.text) > 500

  defp size(t) do
    case String.length(t.text) do
      n when n <= 40 -> "tp-size-xl"
      n when n <= 110 -> "tp-size-l"
      n when n <= 300 -> "tp-size-m"
      _ -> "tp-size-s"
    end
  end
end
