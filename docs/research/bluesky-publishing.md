# Publishing to Bluesky from a single-owner server

Researched 2026-12-18 from primary sources. Planning input only; no application code.

Labels used below:

- **Confirmed**: stated in official docs or a lexicon, or read in Bluesky's own source.
- **Reference code**: read in Bluesky's open-source server or app. The hosted service may run a different build or configuration.
- **Tested**: checked here with a read-only request or a local script. Nothing was posted to Bluesky.
- **Inference**: our conclusion, not a documented promise.

`docs.bsky.app` now redirects to `bsky.network/docs`, and the old docs repo is [deprecated](https://github.com/bluesky-social/bsky-docs). The canonical `app.bsky` lexicons moved to [bluesky-social/bsky](https://github.com/bluesky-social/bsky/tree/54361bce6296160fee0f836b992013e9cdf40b75/lexicons) ([notice](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/lexicons/README.md)); older links to them in the atproto repo are stale.

## Recommendations

1. Sign in with an **app password**. Save and renew the session instead of logging in for each post.
2. Use **plain HTTP calls with Req**. Reconsider `proto_rune` only if we later want OAuth.
3. Send each Echo (one post or a whole thread) as **one `applyWrites` call**, with record keys and full records chosen and saved **before** sending.
4. After a timeout or 5xx, **look the record up before retrying**. Retry with the same keys.
5. Store `uri` and `cid` for every post, plus the thread's root.
6. Treat Echoes as fixed once sent. Editing exists but is too limited to mirror edits to a Thought.
7. Let each post have images **or** a link card, not both.

## 1. Sign-in

| | App password | OAuth |
|---|---|---|
| Official position | [Acceptable for bots and command-line tools](https://atproto.com/guides/sdk-auth); single-purpose apps [may use it](https://bsky.network/docs/oauth-client/) | [Recommended ("should") for apps with their own end-user login](https://atproto.com/guides/auth) |
| Permission | [Broad, but cannot make destructive account changes or manage app passwords](https://atproto.com/specs/xrpc#app-passwords) | Can be [narrowed to specific record types](https://atproto.com/specs/permission) |
| Build cost | Two endpoints and a bearer token | [PKCE, PAR, DPoP with rotating nonces, public client metadata](https://atproto.com/specs/oauth) |
| Server sessions | Refresh token renews on use | Confidential clients: [session may be unlimited, each refresh token at most 180 days](https://atproto.com/specs/oauth#tokens-and-session-lifetime). Public clients: 2 weeks for both |

**Deprecation.** The spec calls the password/JWT scheme ["legacy"](https://atproto.com/specs/xrpc). Product guidance says to use OAuth for people signing in and to [leave app passwords for CLI scripts](https://atproto.com/guides/product-guidelines). We found no removal date, and the current official [bot tutorial](https://atproto.com/guides/bot-tutorial) uses an app password.

**Inference:** this site is closer to a bot than to an app with end-user login, so an app password fits. Keep sign-in separate from publishing so OAuth could replace it.

### Session lifetimes

- Docs say only that the access token [expires after a few minutes and the refresh token lasts longer](https://atproto.com/guides/sdk-auth#api-tokens).
- Reference code: access token [120 minutes, refresh token 90 days](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/packages/pds/src/account-manager/helpers/auth.ts#L36-L85).
- Renew with [`com.atproto.server.refreshSession`](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/lexicons/com/atproto/server/refreshSession.json), sending the *refresh* token. It returns a new pair; save both.
- Reference code: a used refresh token keeps working for [2 hours, and reuse leads to the same next token](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/packages/pds/src/account-manager/account-manager.ts#L596-L655). That softens races and lost responses.
- Hosted accounts get sessions from Bluesky's central ["entryway"](https://bsky.network/docs/entryway/), whose source we did not find. Read the token's expiry and handle `ExpiredToken`; do not hard-code these numbers.

Login (`createSession`) is limited to [30 per 5 minutes and 300 per day per account](https://bsky.network/docs/rate-limits/).

**Where to send requests.** Log in at `https://bsky.social`. The response includes the DID document naming the account's real host (PDS), and Bluesky [encourages calling that host directly](https://bsky.network/docs/entryway/) for everything except session routes.

## 2. Post length

**Confirmed** by the [post lexicon](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/feed/post.json): at most **300 graphemes** and **3,000 UTF-8 bytes**. Both apply. The lexicon spec defines [`maxLength` as UTF-8 bytes and `maxGraphemes` as Unicode grapheme clusters](https://atproto.com/specs/lexicon#string).

```elixir
String.length(text) <= 300 and byte_size(text) <= 3000
```

[`String.length/1`](https://hexdocs.pm/elixir/String.html#length/1) counts graphemes. Bluesky uses [`Intl.Segmenter` or the `unicode-segmenter` package](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/packages/lex/lex-data/src/utf8-grapheme-len.ts).

**Tested:** Elixir 1.19.5 and Node 20's `Intl.Segmenter` agreed on all 12 samples (family emoji, flags, skin tones, CRLF, combining marks, Devanagari, Thai, Korean, Malayalam). Different Unicode versions could still disagree on rare text.

- A URL counts at its *visible* length. The visible text [may be shortened while the facet holds the full URL](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/richtext/facet.json).
- **Inference:** split threads on grapheme boundaries, never through a link, mention or hashtag. Count any "1/5" marker.

## 3. Threads

**Confirmed.** Each reply carries [`reply.root` and `reply.parent`](https://bsky.network/docs/about-bluesky-content/posts/#replies), each a `uri` plus `cid` (a hash of the record). Root is always the first post. Parent is the post directly above; for the second post they are the same.

**Adding days later** uses the same structure. We found no time limit in the lexicon or the reference indexing code. Set `root` to the stored first post, `parent` to the last surviving post in the owner's chain, and `createdAt` to now.

- Reference code marks a reply invalid if its parent is [missing, or belongs to a different root](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/packages/bsky/src/data-plane/server/util.ts#L70-L89). Check that the parent still exists before sending.
- If a post was edited in the Bluesky app, its `cid` changed. Fetch the current one with `getRecord` first. (Reference validation compares URIs, so an old `cid` probably still threads: inference.)
- Bluesky labels only an [unbroken chain by the author from the root](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/unspecced/defs.json#L112-L123) as the author's thread. Reply to the owner's last post, not to someone's comment.
- Give thread posts increasing `createdAt` values. Bluesky's app [adds 1 ms per post because ordering of ties is undefined](https://github.com/bluesky-social/social-app/blob/0c662e8c7b49af86dec1bd79ce2d5d94ff591d7c/src/lib/api/index.ts).

## 4. Links, mentions, hashtags and cards

Bluesky does not parse text on the server's behalf. The client sends [facets](https://bsky.network/docs/about-bluesky-content/post-richtext/):

- `byteStart` (inclusive) and `byteEnd` (exclusive) are **UTF-8 byte** offsets, not characters. In Elixir, `:binary.match/2` and `Regex.run(..., return: :index)` return byte offsets.
- `#link` takes a full `uri`. `#mention` takes a **DID**, so resolve the handle first with `com.atproto.identity.resolveHandle`; it notifies that person. `#tag` takes the tag without `#`, up to 64 graphemes / 640 bytes.
- Facets must not overlap.

**Link cards** use [`app.bsky.embed.external`](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/embed/external.json): `uri`, `title` and `description` are required; `thumb` is an optional image of at most 1,000,000 bytes.

**Who fetches the card?** [The client does](https://bsky.network/docs/about-bluesky-content/posts/#website-card-embeds), including uploading the image. For links to our own site we already have the title, description and image, so nothing needs fetching.

**Images and a card together? No.** `embed` holds [one value](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/feed/post.json). The only combined type, [`recordWithMedia`](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/embed/recordWithMedia.json), pairs a *quoted record* with images, video or a card. Alternatives: images plus a link in the text, or the card on another post in the thread.

## 5. Images

| | [`embed.images`](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/embed/images.json) | [`embed.gallery`](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/embed/gallery.json) (newer) |
|---|---|---|
| Count | 4 | Schema allows 20; clients told to stop at 10 |
| Size each | 2,000,000 bytes | 2,000,000 bytes |
| Alt text | Field required | Field required |
| Aspect ratio | Optional | Required |

- **Size conflict in the docs:** one page still says [1,000,000 bytes in its prose](https://bsky.network/docs/about-bluesky-content/posts/#images-embeds). The lexicon says 2 MB, "formerly limited to 1 MB". Trust the lexicon.
- **Format:** the schema accepts `image/*`; there is no official short list. JPEG, PNG and WebP are the safe choices (inference).
- **Dimensions:** no protocol limit found. Bluesky's app [resizes to at most 4000 px](https://github.com/bluesky-social/social-app/blob/0c662e8c7b49af86dec1bd79ce2d5d94ff591d7c/src/lib/constants.ts#L112-L115).
- **Alt text:** the field must be present but may be empty. No length limit in the schema. We should require real text.
- **Metadata:** [strip EXIF first](https://bsky.network/docs/about-bluesky-content/posts/#images-embeds), since it can contain location. The server does not do it.
- **Upload first** with `uploadBlob`, then use the returned blob in the post. Unused uploads are deleted later; the spec asks servers to keep them [at least one hour](https://atproto.com/specs/blob#usage-and-implementation-guidelines). Upload again if a retry returns `BlobNotFound`.

## 6. Editing and deleting

### Editing now exists, narrowly

- The public API has [`getPostVersions`](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/feed/getPostVersions.json) and an `editedAt` field. **Tested:** the live endpoint responds.
- Reference code accepts [**one** edit within **5 minutes**](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/packages/bsky/src/data-plane/server/indexing/post-edit.ts). Text, languages, facet positions, alt text and added content labels may change. Links, images, cards and reply references may not.
- Bluesky's app also requires an [account at least 7 days old](https://github.com/bluesky-social/social-app/blob/0c662e8c7b49af86dec1bd79ce2d5d94ff591d7c/src/features/editPost/util.ts) and says the hosted service allows 30 seconds' grace.
- **Trap:** the account host accepts *any* `putRecord` update, but Bluesky may [silently ignore it](https://github.com/bluesky-social/social-app/blob/0c662e8c7b49af86dec1bd79ce2d5d94ff591d7c/src/features/editPost/useEditPostMutation.ts). A success response does not mean readers see the edit.

### Deleting

[`deleteRecord`](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/lexicons/com/atproto/repo/deleteRecord.json) deletes a post "or ensures it doesn't exist", so it is safe to repeat.

**Deleting the first post does not delete the others.** They are separate records. Reference code removes only that post; later posts show a ["not found" parent](https://bsky.network/docs/bluesky-api/viewing-threads/#handling-blocks-takedowns-and-not-found), and opening the deleted post's address returns an error. To remove a thread, delete every post, which can be one `applyWrites` call.

## 7. Failures and duplicates

### A thread can be atomic

[`applyWrites`](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/lexicons/com/atproto/repo/applyWrites.json) is a "batch transaction". Reference code runs it in [one database transaction, at most 200 writes](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/packages/pds/src/api/com/atproto/repo/applyWrites.ts). Bluesky's own app [publishes threads this way](https://github.com/bluesky-social/social-app/blob/0c662e8c7b49af86dec1bd79ce2d5d94ff591d7c/src/lib/api/index.ts).

The catch: post 2 must contain post 1's `cid` before post 1 exists, so we compute it ourselves: encode the record as DAG-CBOR, hash with SHA-256, format as a CID.

**Tested:** a roughly 25-line Elixir encoder using only the standard library reproduced the server's `cid` for 40 of 40 real public posts, including posts with replies, facets, images, video and cards. The record must include `$type`. We send no floats, which keeps the encoder small.

The alternative, one `createRecord` per post, avoids computing hashes but can leave a half-published thread visible and needs resume logic.

### Avoiding duplicates

Post keys are [TIDs](https://atproto.com/specs/tid): 13 characters made from a microsecond timestamp and a random clock ID. The client may choose them.

| Call | Repeat with the same key |
|---|---|
| `createRecord`, no key | Creates a **duplicate post** |
| `createRecord` / `applyWrites#create`, our key | Refused, no duplicate. Reference code [throws a plain error](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/packages/repo/src/mst/mst.ts#L219-L232), which becomes a [generic HTTP 500 with the reason hidden](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/packages/xrpc-server/src/errors.ts) |
| `putRecord`, our key, identical record | [No change, returns success](https://github.com/bluesky-social/atproto/blob/c359beb45a1565b88ccae524c5ba6215e45d2bff/packages/pds/src/api/com/atproto/repo/putRecord.ts#L123-L129) |
| `putRecord`, our key, different record | Overwrites; add `swapRecord: null` to mean "create only" |

**"Already published" and "server broke" can look the same**, so do not interpret a 500. Suggested flow:

1. Before sending, save the keys, exact records (including `createdAt`) and computed `cid`s.
2. Send one `applyWrites` with `validate: true`.
3. On success, store the returned `uri` and `cid` values.
4. On a timeout or 5xx, call `getRecord` for the first key. Present with the expected `cid` means published. Absent means retry the identical request.
5. On a 400, stop and show the owner the error. On a 429, wait until `ratelimit-reset`.

Because the write is atomic, finding the first post means all were written, unless something was deleted since. Never regenerate keys or `createdAt` on retry. Req's default retry mode [does not retry POST](https://hexdocs.pm/req/Req.Steps.html#retry/1), so this stays in our control.

## 8. Rate limits

From the [rate limit docs](https://bsky.network/docs/rate-limits/):

- Writes: **5,000 points per hour, 35,000 per day** per account. Create 3, update 2, delete 1. A 10-post thread costs 30.
- All requests: 3,000 per 5 minutes per IP. **Tested:** `bsky.social` returned `ratelimit-policy: 3000;w=300`.
- General upload ceiling: 50 MB per file; the post's own image limit is far lower.
- Over the limit returns HTTP 429.

Personal use will not approach these.

## 9. Reading replies and likes later

| Need | Endpoint | Sign-in |
|---|---|---|
| Counts (likes, replies, reposts, quotes) for up to 25 posts | [`getPosts`](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/feed/getPosts.json) | No |
| Reply tree | [`getPostThread`](https://bsky.network/docs/bluesky-api/viewing-threads/) | No |
| Who liked / reposted / quoted | [`getLikes`](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/feed/getLikes.json), `getRepostedBy`, `getQuotes` | No |
| Activity feed (likes, replies, mentions…) | [`listNotifications`](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/notification/listNotifications.json) | Yes |
| Live stream | [Jetstream](https://bsky.network/docs/jetstream/) | Not needed for this project |

Public reads should use [`https://public.api.bsky.app`](https://bsky.network/docs/api-directory/), which is cached. **Tested:** `getLikes` and `getPostThread` worked there without signing in. Avoid `app.bsky.unspecced.*`, including `getPostThreadV2`: its own description says it [will change without notice](https://github.com/bluesky-social/bsky/blob/54361bce6296160fee0f836b992013e9cdf40b75/lexicons/app/bsky/unspecced/getPostThreadV2.json).

## 10. Elixir library or Req?

Release data from hex.pm on 2026-12-18:

| Package | Latest | Released | Notes |
|---|---|---|---|
| [`proto_rune`](https://hex.pm/packages/proto_rune) | 2.0.0 | 2026-11-29 | Most complete: sessions, OAuth, rich text, `applyWrites`, CBOR and CID |
| [`atex`](https://hex.pm/packages/atex) | 0.10.0 | 2026-06-29 | The Elixir SDK [listed on atproto.com](https://atproto.com/sdks); listed with no Bluesky helpers |
| [`latch`](https://hex.pm/packages/latch) | 0.9.1 | 2026-10-25 | OAuth only |
| [`exosphere`](https://hex.pm/packages/exosphere) | 0.7.0 | 2026-11-09 | General clients, pre-1.0 |
| [`broadcast`](https://hex.pm/packages/broadcast) | 0.2.0 | 2025-04-08 | Posts to Bluesky and Mastodon; no release in 20 months |
| [`bluesky_ex`](https://hex.pm/packages/bluesky_ex), [`atproto`](https://hex.pm/packages/atproto) | 0.1.x | 2023 | Inactive |

**Recommendation: Req.** We need about seven calls: create session, refresh session, upload blob, apply writes, get record, delete record and resolve handle. Req is already the project's required HTTP client.

`proto_rune` is maintained, but:

- It released 1.0.0 on 2026-11-18 and 2.0.0 eleven days later, so its API is still moving.
- It brings its own HTTP layer (`:httpc` or Finch) and a WebSocket dependency.
- Its [`put_record`](https://github.com/zoedsoupe/proto_rune/blob/34bfd1c3d0ffcf0b93f780c388afea4935d040ef/lib/proto_rune/atproto/repo.ex) cannot send `swapRecord: null`.
- The hard parts here (stable keys, retries, thread splitting) would still be ours.

Its CBOR and CID modules are a useful cross-check for ours. If we choose OAuth, look again at `proto_rune` and `latch` rather than writing DPoP by hand.

## Could not confirm

- **Hosted session lifetimes.** 120 minutes and 90 days come from reference code, and the docs' "a few minutes" disagrees.
- **Hosted duplicate-key response.** The HTTP 500 comes from reading code, not from a test. The lookup-first flow works either way.
- **Edit rules on the hosted service.** The limits come from reference and app code; no official announcement or docs page was found.
- **Any end date for app passwords.** None found.
- **What readers see for a reply flagged as having an invalid root.** The flag is in the reference code; its visible effect was not traced.
- **An official list of image formats or maximum dimensions.**
- **An end-to-end post.** Try one thread, one retry and one delete on a throwaway account before building on this.
