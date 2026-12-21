defmodule BrilliantFantasticWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use BrilliantFantasticWeb, :html

  alias BrilliantFantasticWeb.Components.Illustrations

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @default_description_lede "Brilliant Fantastic — Jamie Wright, principal-level software engineer with 20+ years of experience."

  @doc """
  Renders Open Graph, Twitter Card, and SEO meta tags.

  Reads its values from the same assigns each page already sets
  (`page_title`, plus optional `page_description`, `page_image`,
  `page_image_alt`, `page_url_path`, `page_type`, `page_article`).
  Builds absolute URLs from the endpoint so the tags work in link
  previews.
  """
  attr :page_title, :string, default: nil
  attr :page_description, :string, default: nil
  attr :page_image, :string, default: nil
  attr :page_image_alt, :string, default: nil
  attr :page_url_path, :string, default: "/"
  attr :page_type, :string, default: "website"
  attr :page_article, :any, default: nil

  def social_meta(assigns) do
    base = BrilliantFantasticWeb.Endpoint.url()

    og_title =
      if assigns.page_title,
        do: "Brilliant Fantastic // #{assigns.page_title}",
        else: "Brilliant Fantastic"

    description = assigns.page_description || "#{@default_description_lede} #{hire_blurb()}"
    image_url = base <> (assigns.page_image || random_photo_path())
    page_url = base <> assigns.page_url_path

    # The alt only describes `page_image`. Without one we fall back to a random
    # photo, which the alt would misdescribe, so drop it.
    image_alt = assigns.page_image && assigns.page_image_alt

    assigns =
      assigns
      |> assign(:og_title, og_title)
      |> assign(:description, description)
      |> assign(:image_url, image_url)
      |> assign(:image_alt, image_alt)
      |> assign(:page_url, page_url)

    ~H"""
    <meta name="description" content={@description} />
    <link rel="canonical" href={@page_url} />

    <meta property="og:type" content={@page_type} />
    <meta property="og:site_name" content="Brilliant Fantastic" />
    <meta property="og:title" content={@og_title} />
    <meta property="og:description" content={@description} />
    <meta property="og:url" content={@page_url} />
    <meta property="og:image" content={@image_url} />
    <meta :if={@image_alt} property="og:image:alt" content={@image_alt} />

    <meta name="twitter:card" content="summary_large_image" />
    <meta name="twitter:title" content={@og_title} />
    <meta name="twitter:description" content={@description} />
    <meta name="twitter:image" content={@image_url} />
    <meta :if={@image_alt} name="twitter:image:alt" content={@image_alt} />

    <%= if @page_article do %>
      <meta property="article:published_time" content={Date.to_iso8601(@page_article.date)} />
      <meta property="article:author" content={@page_article.author} />
      <%= for tag <- @page_article.tags || [] do %>
        <meta property="article:tag" content={tag} />
      <% end %>
    <% end %>
    """
  end

  defp random_photo_path do
    side = Enum.random([:brilliant, :fantastic])

    case BrilliantFantastic.Photos.random(side) do
      nil -> "/apple-touch-icon.png"
      photo -> BrilliantFantastic.Photos.src(photo)
    end
  end

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="navbar px-4 sm:px-6 lg:px-8">
      <div class="flex-1">
        <a href="/" class="flex-1 flex w-fit items-center gap-2">
          <img src={~p"/images/logo.svg"} width="36" />
          <span class="text-sm font-semibold">v{Application.spec(:phoenix, :vsn)}</span>
        </a>
      </div>
      <div class="flex-none">
        <ul class="flex flex-column px-1 space-x-4 items-center">
          <li>
            <a href="https://phoenixframework.org/" class="btn btn-ghost">Website</a>
          </li>
          <li>
            <a href="https://github.com/phoenixframework/phoenix" class="btn btn-ghost">GitHub</a>
          </li>
          <li>
            <.theme_toggle />
          </li>
          <li>
            <a href="https://hexdocs.pm/phoenix/overview.html" class="btn btn-primary">
              Get Started <span aria-hidden="true">&rarr;</span>
            </a>
          </li>
        </ul>
      </div>
    </header>

    <main class="px-4 py-20 sm:px-6 lg:px-8">
      <div class="mx-auto max-w-2xl space-y-4">
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides brilliant vs fantastic theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  attr :randomize, :boolean,
    default: false,
    doc: "Also push randomize-direction on fantastic click"

  def theme_toggle(assigns) do
    fantastic_click =
      if assigns.randomize do
        JS.dispatch("phx:set-theme") |> JS.push("randomize-direction")
      else
        JS.dispatch("phx:set-theme")
      end

    assigns = assign(assigns, :fantastic_click, fantastic_click)

    ~H"""
    <div class="theme-toggle flex flex-row items-baseline gap-3">
      <button
        class="flex items-center justify-center cursor-pointer"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="brilliant"
      >
        <span class="toggle-letter toggle-letter-b">B</span>
      </button>

      <button
        class="flex items-center justify-center cursor-pointer"
        phx-click={@fantastic_click}
        data-phx-theme="fantastic"
      >
        <span class="toggle-letter toggle-letter-f">f</span>
      </button>
    </div>
    """
  end

  @doc """
  Renders a sticky responsive navigation menu.

  Desktop shows a horizontal link bar; mobile shows a hamburger button
  that opens a full-screen overlay. Uses daisyUI semantic color classes
  so it automatically adapts to the active theme.
  """
  attr :morph, :boolean,
    default: false,
    doc: "Enable scroll-driven morph animation (home page only)"

  attr :randomize_direction, :boolean, default: false, doc: "Pass randomize to theme toggle"

  def nav_menu(assigns) do
    ~H"""
    <nav
      id="section-nav"
      class="sticky top-0 z-20 bg-base-200/90 backdrop-blur border-b border-base-300"
    >
      <%!-- Desktop: horizontal links spread across full width --%>
      <div class="hidden lg:flex items-center justify-between px-6 lg:px-16 py-3">
        <a href="/" class={["font-display text-xl", if(@morph, do: "nav-logo")]}>
          Brilliant Fantastic
        </a>
        <a
          href="/blog"
          class="font-display tracking-wide text-base-content/70 hover:text-primary transition-colors"
        >
          Blog
        </a>
        <a
          :if={BrilliantFantastic.Thoughts.enabled?()}
          href="/thoughts"
          class="font-display tracking-wide text-base-content/70 hover:text-primary transition-colors"
        >
          Thoughts
        </a>
        <a
          href="/projects"
          class="font-display tracking-wide text-base-content/70 hover:text-primary transition-colors"
        >
          Projects
        </a>
        <div class="relative">
          <a
            href="/for_hire"
            class="font-display tracking-wide text-base-content/70 hover:text-primary transition-colors"
          >
            For Hire
          </a>
          <.available_sign :if={available_for_hire?()} />
        </div>
        <a
          href="/#contact"
          class="font-display tracking-wide text-base-content/70 hover:text-primary transition-colors"
        >
          Contact
        </a>
        <div id={if(@morph, do: "theme-toggle-nav")}>
          <.theme_toggle randomize={@randomize_direction} />
        </div>
      </div>

      <%!-- Mobile: hamburger + vertical menu --%>
      <div class="lg:hidden">
        <div class="flex items-center justify-between px-6 py-3">
          <a href="/" class={["font-display text-xl", if(@morph, do: "nav-logo")]}>
            Brilliant Fantastic
          </a>
          <div class="flex items-center gap-3">
            <div id={if(@morph, do: "theme-toggle-nav-mobile")}>
              <.theme_toggle randomize={@randomize_direction} />
            </div>
            <button phx-click={JS.toggle(to: "#mobile-menu")} aria-label="Toggle menu">
              <.icon name="hero-bars-3" class="size-6" />
            </button>
          </div>
        </div>

        <ul
          id="mobile-menu"
          class="hidden menu menu-vertical bg-base-200/90 border-t border-base-300 px-6 pb-4"
        >
          <li><a href="/blog" class="font-display text-lg">Blog</a></li>
          <li :if={BrilliantFantastic.Thoughts.enabled?()}>
            <a href="/thoughts" class="font-display text-lg">Thoughts</a>
          </li>
          <li><a href="/projects" class="font-display text-lg">Projects</a></li>
          <li><a href="/for_hire" class="font-display text-lg">For Hire</a></li>
          <li><a href="/#contact" class="font-display text-lg">Contact</a></li>
        </ul>
      </div>
    </nav>
    """
  end

  @doc """
  Renders the site-wide footer with the large Brillfan logo lockup.
  """
  def site_footer(assigns) do
    ~H"""
    <footer class="relative z-10 border-t border-base-300 bg-base-200/70 backdrop-blur">
      <div class="px-6 lg:px-16 py-20 lg:py-32">
        <div class="flex flex-col sm:flex-row items-center justify-center gap-8 sm:gap-12 lg:gap-16">
          <img
            src={~p"/images/brillfan-robot.svg"}
            alt="Brillfan, the Brilliant Fantastic robot mascot"
            class="w-40 sm:w-48 lg:w-72 h-auto select-none"
            draggable="false"
          />
          <div class="font-display leading-[0.9] text-center sm:text-left">
            <span class="block text-6xl sm:text-7xl lg:text-9xl">brilliant</span>
            <span class="block text-6xl sm:text-7xl lg:text-9xl text-primary">fantastic</span>
          </div>
        </div>

        <p class="mt-16 text-center text-sm text-base-content/60">
          &copy; {DateTime.utc_now().year} Brilliant Fantastic. &#47; Established 2006.
        </p>
      </div>
    </footer>
    """
  end

  @doc """
  Whether to advertise availability for hire.

  Flip `:available_for_hire` in `config/config.exs` to turn the
  advertising off: it hides the nav's "Available" sign and softens the
  meet-Jamie link to "Hire me". The For Hire page itself is unaffected.
  """
  def available_for_hire?, do: Application.get_env(:bf, :available_for_hire, true)

  @doc """
  The closing sentence shared by the site's meta descriptions.
  """
  def hire_blurb do
    if available_for_hire?(),
      do: "Available for contract or full-time work.",
      else: "Reach out if I can help."
  end

  @doc """
  Renders the small "Available" shop sign that hangs under the For Hire
  nav link and swings in on load.
  """
  def available_sign(assigns) do
    ~H"""
    <span class="nav-available-sign" aria-hidden="true">
      <svg viewBox="0 0 56 64" xmlns="http://www.w3.org/2000/svg">
        <%!-- Twin cords --%>
        <path
          d="M22 0 L22 14 M34 0 L34 14"
          stroke="currentColor"
          stroke-width="1.25"
          fill="none"
          opacity="0.7"
        />
        <%!-- Hook rings --%>
        <circle cx="22" cy="14" r="1.6" fill="none" stroke="currentColor" stroke-width="1" />
        <circle cx="34" cy="14" r="1.6" fill="none" stroke="currentColor" stroke-width="1" />
        <%!-- Sign body --%>
        <rect
          x="4"
          y="18"
          width="48"
          height="40"
          class="fill-primary stroke-base-content"
          stroke-width="1.5"
          rx="1"
        />
        <%!-- Inner double border --%>
        <rect
          x="7"
          y="21"
          width="42"
          height="34"
          fill="none"
          class="stroke-primary-content"
          stroke-width="0.6"
          opacity="0.7"
        />
        <%!-- Text --%>
        <text
          x="28"
          y="42"
          text-anchor="middle"
          font-family="serif"
          font-weight="700"
          font-size="8.5"
          letter-spacing="0.6"
          class="fill-primary-content"
        >
          AVAILABLE
        </text>
      </svg>
    </span>
    """
  end

  @doc """
  Renders a decorative background of scattered sparkle shapes.

  Only visible when the fantastic theme is active, using the
  `hidden fantastic:block` CSS variant mechanism.
  """
  def sparkle_background(assigns) do
    ~H"""
    <div
      class="hidden fantastic:block fixed inset-0 z-0 overflow-hidden pointer-events-none"
      style="color: var(--color-sparkle)"
      aria-hidden="true"
    >
      <.sparkle class="absolute w-2 opacity-40" style="top: 3%; left: 12%;" />
      <.sparkle class="absolute w-4 opacity-40" style="top: 7%; left: 55%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 11%; left: 82%;" />
      <.sparkle class="absolute w-3 opacity-40" style="top: 15%; left: 30%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 18%; left: 68%;" />
      <.sparkle class="absolute w-4 opacity-40" style="top: 22%; left: 5%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 26%; left: 44%;" />
      <.sparkle class="absolute w-3 opacity-40" style="top: 30%; left: 91%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 34%; left: 18%;" />
      <.sparkle class="absolute w-4 opacity-40" style="top: 38%; left: 76%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 42%; left: 38%;" />
      <.sparkle class="absolute w-3 opacity-40" style="top: 46%; left: 62%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 50%; left: 8%;" />
      <.sparkle class="absolute w-4 opacity-40" style="top: 53%; left: 50%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 57%; left: 25%;" />
      <.sparkle class="absolute w-3 opacity-40" style="top: 61%; left: 85%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 65%; left: 42%;" />
      <.sparkle class="absolute w-4 opacity-40" style="top: 69%; left: 15%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 73%; left: 70%;" />
      <.sparkle class="absolute w-3 opacity-40" style="top: 77%; left: 33%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 80%; left: 58%;" />
      <.sparkle class="absolute w-4 opacity-40" style="top: 84%; left: 88%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 88%; left: 20%;" />
      <.sparkle class="absolute w-3 opacity-40" style="top: 92%; left: 48%;" />
      <.sparkle class="absolute w-2 opacity-40" style="top: 96%; left: 75%;" />
    </div>
    """
  end

  attr :class, :string, default: nil
  attr :style, :string, default: nil

  defp sparkle(assigns) do
    ~H"""
    <svg
      class={@class}
      style={@style}
      viewBox="0 0 20 20"
      fill="currentColor"
      xmlns="http://www.w3.org/2000/svg"
    >
      <path d="M10 0 L12 8 L20 10 L12 12 L10 20 L8 12 L0 10 L8 8 Z" />
    </svg>
    """
  end

  @doc """
  Renders a decorative background of animated SVG illustrations.

  Only visible when the fantastic theme is active, using the
  `hidden fantastic:block` CSS variant mechanism.
  """
  def robot_background(assigns) do
    ~H"""
    <div
      id="robot-background"
      class="hidden fantastic:block fixed inset-0 z-0 overflow-hidden pointer-events-none"
      aria-hidden="true"
    >
      <Illustrations.sad_cactus
        class="absolute w-10 opacity-30 robot-animate-wobble"
        style="top: 5%; left: 8%;"
      />
      <Illustrations.ufo_beaming_cat
        class="absolute w-12 opacity-30 robot-animate-zigzag"
        style="top: 20%; left: 72%;"
      />
      <Illustrations.skull_flower
        class="absolute w-8 opacity-30 robot-animate-swoop"
        style="top: 55%; left: 4%;"
      />
      <Illustrations.cool_ghost
        class="absolute w-10 opacity-30 robot-animate-wander"
        style="top: 68%; left: 58%;"
      />
      <Illustrations.palm_and_moon
        class="absolute w-10 opacity-30 robot-animate-drift"
        style="top: 12%; left: 38%;"
      />
      <Illustrations.alien_head
        class="absolute w-8 opacity-30 robot-animate-wobble"
        style="top: 30%; left: 15%;"
      />
      <Illustrations.snake_and_dagger
        class="absolute w-8 opacity-30 robot-animate-zigzag"
        style="top: 45%; left: 85%;"
      />
      <Illustrations.cute_reaper
        class="absolute w-10 opacity-30 robot-animate-swoop"
        style="top: 78%; left: 22%;"
      />
      <Illustrations.cosmic_eye
        class="absolute w-12 opacity-30 robot-animate-wander"
        style="top: 38%; left: 48%;"
      />
      <Illustrations.melting_face
        class="absolute w-8 opacity-30 robot-animate-drift"
        style="top: 62%; left: 35%;"
      />
      <Illustrations.floating_helmet
        class="absolute w-10 opacity-30 robot-animate-wobble"
        style="top: 85%; left: 70%;"
      />
      <Illustrations.all_seeing_hand
        class="absolute w-8 opacity-30 robot-animate-swoop"
        style="top: 8%; left: 55%;"
      />
      <Illustrations.broken_heart
        class="absolute w-8 opacity-30 robot-animate-wander"
        style="top: 48%; left: 18%;"
      />
      <Illustrations.mushroom
        class="absolute w-10 opacity-30 robot-animate-drift"
        style="top: 88%; left: 45%;"
      />
      <Illustrations.coffin_flower
        class="absolute w-6 opacity-30 robot-animate-zigzag"
        style="top: 25%; left: 50%;"
      />
    </div>
    """
  end
end
