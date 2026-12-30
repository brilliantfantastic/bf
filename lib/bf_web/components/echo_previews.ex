defmodule BrilliantFantasticWeb.EchoPreviews do
  @moduledoc """
  Echoes drawn as the platforms show them, for the composer: a Bluesky
  thread and a LinkedIn post or comment, with the connected account's
  name and picture. Drawn by the site from what will be sent; nothing is
  fetched from the platforms.

  Each comes in two sizes. `compact` is for the composer, beside the text
  being written, where the photos and card are already on show above: it
  stands them in with a line each. The full size, for the review, lays
  out the photos and card as the platform does.

  An account is a map of `:name`, `:handle` (Bluesky only) and `:avatar`
  (a URL, or `nil` for an initial in its place).
  """
  use BrilliantFantasticWeb, :html

  alias BrilliantFantastic.Media
  alias BrilliantFantastic.Thoughts.{Text, Thought}

  # About where LinkedIn folds a post behind "…see more": three lines, or
  # around 210 characters, whichever comes first.
  @fold_lines 3
  @fold_chars 210

  @doc """
  A Bluesky thread, each post hanging off the one above. A follow-up that
  replies on Bluesky shows the Thought it replies to above it, faded.

  Posts are `"<prefix>-<n>"`, counting from 1; the photos are
  `"<prefix>-photos"` and the card `"<prefix>-card"`.
  """
  attr :id, :string, required: true
  attr :prefix, :string, required: true
  attr :account, :map, required: true
  attr :thread, :list, required: true
  attr :handles, :map, required: true
  attr :photos, :list, default: []
  attr :card, :map, default: nil
  attr :card_post, :integer, default: nil, doc: "the post the card goes on, counting from 1"
  attr :parent, Thought, default: nil, doc: "the Thought it replies to"
  attr :compact, :boolean, default: false

  def bluesky_thread(assigns) do
    ~H"""
    <ol id={@id} class={["bsky-feed", @compact && "bsky-feed-compact"]}>
      <li :if={@parent} id={"#{@prefix}-parent"} class="bsky-post bsky-post-parent">
        <.bluesky_gutter account={@account} line?={true} />
        <div class="min-w-0">
          <.bluesky_head account={@account} time="earlier" />
          <p class="line-clamp-3 whitespace-pre-line">{@parent.body}</p>
        </div>
      </li>
      <li
        :for={{post, index} <- Enum.with_index(@thread, 1)}
        id={"#{@prefix}-#{index}"}
        class="bsky-post"
      >
        <.bluesky_gutter account={@account} line?={index < length(@thread)} />
        <div class="min-w-0">
          <.bluesky_head account={@account} time="now" />
          <p class="whitespace-pre-wrap" phx-no-format><.bluesky_text text={post} handles={@handles} /></p>
          <%= if @compact do %>
            <p :if={@photos != [] and index == 1} id={"#{@prefix}-photos"} class="echo-chip">
              <.icon name="hero-photo" class="size-3.5" /> {photo_count(@photos)}
            </p>
            <p :if={@card && index == @card_post} id={"#{@prefix}-card"} class="echo-chip">
              <.icon name="hero-link" class="size-3.5" /> Link card · {Text.site(@card.url)}
            </p>
            <span class="mt-1 block text-right text-xs text-base-content/50">
              {String.length(post)}/{Text.Bluesky.limit()}
            </span>
          <% else %>
            <.photo_grid
              :if={@photos != [] and index == 1}
              id={"#{@prefix}-photos"}
              class="bsky-photos"
              photos={@photos}
            />
            <.bluesky_card :if={@card && index == @card_post} id={"#{@prefix}-card"} card={@card} />
            <div class="bsky-actions" aria-hidden="true">
              <.icon name="hero-chat-bubble-oval-left" class="size-4" />
              <.icon name="hero-arrow-path-rounded-square" class="size-4" />
              <.icon name="hero-heart" class="size-4" />
              <.icon name="hero-ellipsis-horizontal" class="size-4" />
            </div>
          <% end %>
        </div>
      </li>
    </ol>
    """
  end

  attr :account, :map, required: true
  attr :line?, :boolean, required: true

  defp bluesky_gutter(assigns) do
    ~H"""
    <div class="bsky-gutter">
      <.avatar account={@account} class="size-10" />
      <span :if={@line?} class="bsky-line" aria-hidden="true"></span>
    </div>
    """
  end

  attr :account, :map, required: true
  attr :time, :string, required: true

  defp bluesky_head(assigns) do
    ~H"""
    <p class="flex min-w-0 items-baseline gap-1 text-[0.9375rem] leading-tight">
      <span class="truncate font-semibold">{@account.name}</span>
      <span :if={@account.handle} class="truncate text-base-content/55">@{@account.handle}</span>
      <span class="shrink-0 text-base-content/55">· {@time}</span>
    </p>
    """
  end

  attr :id, :string, required: true
  attr :card, :map, required: true

  # Bluesky's link card: the picture, then the title, the description
  # and, under a rule, the site.
  defp bluesky_card(assigns) do
    assigns = assign(assigns, :image, card_image(assigns.card))

    ~H"""
    <div id={@id} class="bsky-card">
      <img :if={@image} src={@image} alt="" class="aspect-[1.91/1] w-full object-cover" />
      <div class="space-y-0.5 px-3 pt-2.5 pb-2">
        <p class="line-clamp-2 font-semibold leading-snug">{@card.title}</p>
        <p :if={@card.description not in [nil, ""]} class="line-clamp-2 text-sm text-base-content/70">
          {@card.description}
        </p>
      </div>
      <p class="mx-3 flex items-center gap-1 border-t border-base-300 py-2 text-xs text-base-content/55">
        <.icon name="hero-globe-alt" class="size-3.5" /> {Text.site(@card.url)}
      </p>
    </div>
    """
  end

  @doc """
  A Bluesky post with its links, hashtags and mentions marked as they'll
  be sent. A mention no account has is marked as going out plain. On one
  line, because it's shown with whitespace-pre-wrap.
  """
  attr :text, :string, required: true
  attr :handles, :map, required: true

  def bluesky_text(assigns) do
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

  @doc """
  A LinkedIn post: the account, the text folded where LinkedIn folds it
  behind "…see more", then the photos or the article card.

  The post is `"<prefix>-post"`, its photos `"<prefix>-photos"`, its card
  `"<prefix>-card"`, and the fold's button `"<prefix>-see-more"`.
  """
  attr :prefix, :string, required: true
  attr :account, :map, required: true
  attr :text, :string, required: true
  attr :photos, :list, default: []
  attr :card, :map, default: nil
  attr :compact, :boolean, default: false

  def linkedin_post(assigns) do
    ~H"""
    <article id={"#{@prefix}-post"} class={["li-post", @compact && "li-post-compact"]}>
      <div class="flex items-center gap-2 px-4 pt-3">
        <.avatar account={@account} class="size-12" />
        <div class="min-w-0 leading-tight">
          <p class="truncate font-semibold">{@account.name}</p>
          <p class="flex items-center gap-1 text-xs text-base-content/55">
            now · <.icon name="hero-globe-americas-micro" class="size-3" />
          </p>
        </div>
      </div>
      <.linkedin_text prefix={@prefix} text={@text} class="px-4 pt-2 pb-3" />
      <%= if @compact do %>
        <div :if={@photos != [] or @card} class="flex flex-wrap gap-x-3 px-4 pb-3">
          <p :if={@photos != []} id={"#{@prefix}-photos"} class="echo-chip mt-0">
            <.icon name="hero-photo" class="size-3.5" /> {photo_count(@photos)}
          </p>
          <p :if={@card} id={"#{@prefix}-card"} class="echo-chip mt-0">
            <.icon name="hero-link" class="size-3.5" /> Article · {Text.site(@card.url)}
          </p>
        </div>
      <% else %>
        <.photo_grid :if={@photos != []} id={"#{@prefix}-photos"} class="li-photos" photos={@photos} />
        <.linkedin_card :if={@card} id={"#{@prefix}-card"} card={@card} />
        <div class="li-actions" aria-hidden="true">
          <span><.icon name="hero-hand-thumb-up" class="size-4" /> Like</span>
          <span><.icon name="hero-chat-bubble-left-ellipsis" class="size-4" /> Comment</span>
          <span><.icon name="hero-arrow-path-rounded-square" class="size-4" /> Repost</span>
          <span><.icon name="hero-paper-airplane" class="size-4" /> Send</span>
        </div>
      <% end %>
    </article>
    """
  end

  @doc """
  A comment on LinkedIn, under the post it comments on, which is faded
  and cut short. The compact one leaves the post out.

  The post is `"<prefix>-root"` and the comment `"<prefix>-comment"`.
  """
  attr :prefix, :string, required: true
  attr :account, :map, required: true
  attr :text, :string, required: true
  attr :root, Thought, default: nil, doc: "the Thought whose post it comments on"
  attr :compact, :boolean, default: false

  def linkedin_comment(assigns) do
    ~H"""
    <div class={["li-post", @compact && "li-post-compact"]}>
      <div :if={@root && not @compact} id={"#{@prefix}-root"} class="li-root">
        <div class="flex items-center gap-2">
          <.avatar account={@account} class="size-8" />
          <p class="truncate text-sm font-semibold">{@account.name}</p>
        </div>
        <p class="mt-1.5 line-clamp-2 whitespace-pre-line text-sm">{@root.body}</p>
      </div>
      <div id={"#{@prefix}-comment"} class="flex gap-2 px-4 py-3">
        <.avatar account={@account} class="size-8" />
        <div class="min-w-0 flex-1">
          <div class="li-bubble">
            <p class="flex items-baseline justify-between gap-2 text-sm leading-tight">
              <span class="truncate font-semibold">{@account.name}</span>
              <span class="shrink-0 text-xs text-base-content/55">now</span>
            </p>
            <p class="mt-1 whitespace-pre-wrap text-sm">{@text}</p>
          </div>
          <p class="mt-1 px-3 text-xs font-semibold text-base-content/55" aria-hidden="true">
            Like · Reply
          </p>
        </div>
      </div>
    </div>
    """
  end

  attr :prefix, :string, required: true
  attr :text, :string, required: true
  attr :class, :string, default: nil

  # The text up to LinkedIn's fold, and the rest behind "…see more".
  defp linkedin_text(assigns) do
    {shown, rest} = fold(assigns.text)
    assigns = assign(assigns, shown: shown, rest: rest)

    ~H"""
    <p class={["whitespace-pre-wrap", @class]} phx-no-format>{@shown}<span
        :if={@rest}
        id={"#{@prefix}-rest"}
        class="hidden"
      >{@rest}</span><button
        :if={@rest}
        id={"#{@prefix}-see-more"}
        type="button"
        phx-click={JS.show(to: "##{@prefix}-rest", display: "inline") |> JS.hide()}
        class="li-see-more"
      >…see more</button></p>
    """
  end

  @doc """
  Splits a LinkedIn post where LinkedIn folds it: the part shown, and the
  rest, or `nil` when it all shows. Rejoined, the two are the text.
  """
  @spec fold(String.t()) :: {String.t(), String.t() | nil}
  def fold(text) do
    by_lines =
      text
      |> String.split("\n")
      |> Enum.take(@fold_lines)
      |> Enum.join("\n")

    shown =
      if String.length(by_lines) > @fold_chars,
        do: by_lines |> String.slice(0, @fold_chars) |> back_to_word(),
        else: by_lines

    shown = String.trim_trailing(shown)

    case String.split_at(text, String.length(shown)) do
      {shown, ""} -> {shown, nil}
      {shown, rest} -> if String.trim(rest) == "", do: {text, nil}, else: {shown, rest}
    end
  end

  defp back_to_word(cut) do
    case Regex.run(~r/^(.*\S)\s+\S*$/s, cut) do
      [_cut, word_end] -> word_end
      nil -> cut
    end
  end

  attr :id, :string, required: true
  attr :card, :map, required: true

  # LinkedIn's article card: a small picture beside the title and site.
  defp linkedin_card(assigns) do
    assigns = assign(assigns, :image, card_image(assigns.card))

    ~H"""
    <div id={@id} class="li-card">
      <img :if={@image} src={@image} alt="" class="aspect-[1.91/1] w-32 shrink-0 object-cover" />
      <div class="min-w-0 space-y-0.5 self-center px-3 py-2">
        <p class="line-clamp-2 text-sm font-semibold leading-snug">{@card.title}</p>
        <p class="text-xs text-base-content/55">{Text.site(@card.url)}</p>
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :class, :string, required: true
  attr :photos, :list, required: true

  # The photos, laid out by how many there are (see the CSS for each
  # platform's layout), with alt text on each.
  defp photo_grid(assigns) do
    ~H"""
    <ul id={@id} class={[@class, "#{@class}-#{length(@photos)}"]}>
      <li :for={photo <- @photos}>
        <img src={Media.url(photo.key)} alt={photo.alt} />
      </li>
    </ul>
    """
  end

  attr :account, :map, required: true
  attr :class, :string, required: true

  # The account's picture, or its initial when there isn't one.
  defp avatar(assigns) do
    ~H"""
    <img
      :if={@account.avatar}
      src={@account.avatar}
      alt=""
      class={["echo-avatar", @class]}
      referrerpolicy="no-referrer"
    />
    <span
      :if={!@account.avatar}
      class={["echo-avatar echo-avatar-initial", @class]}
      aria-hidden="true"
    >
      {initial(@account.name)}
    </span>
    """
  end

  defp initial(name),
    do: (name |> String.trim_leading("@") |> String.first() || "?") |> String.upcase()

  defp card_image(card), do: Media.url(card.image_key) || Map.get(card, :image_url)

  defp photo_count([_]), do: "1 photo"
  defp photo_count(photos), do: "#{length(photos)} photos"
end
