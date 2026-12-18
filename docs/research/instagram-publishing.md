# Publishing Thoughts to Instagram

Researched 18 December 2026. Scope: a single-owner site that publishes copies ("Echoes") of the owner's posts ("Thoughts") to the owner's own Instagram account through Meta's official API.

Labels used below:

- **Confirmed**: stated in Meta's developer docs, linked.
- **Inference**: our reading or a design choice, not stated by Meta.
- **Secondary**: rests on a non-Meta source.

Nothing here was tested against a live account. The `developers.facebook.com` pages were readable. `help.instagram.com` redirected to a login page, so Help Center claims rest on search-result summaries and are marked Secondary.

## Short answers

| Question | Answer |
| --- | --- |
| Account type | Business or Creator, set to public. Personal accounts cannot use the API. |
| Which API setup | **Unified Login.** New apps can no longer set up Instagram Login. |
| Facebook Page | Not needed, except to delete posts through the API. |
| App Review | Not needed for your own account. |
| Are posts public? | Take the app Live first. Development-mode posts appear to be visible only to people with a role on the app. |
| Token | Unified Login tokens can be set to never expire, but can still be invalidated. |
| Text-only post | Not possible. An image or video is required. |
| Image | JPEG, up to 8 MB, 4:5 to 1.91:1, fetched by Meta from a public URL. |
| Alt text | Supported, up to 1,000 characters. |
| Caption | Up to 2,200 characters, 30 hashtags, 20 @ tags. |
| Edit through the API | Not possible. |
| Delete through the API | Yes, but documented only for Facebook Login with a linked Page. |
| Follow-up | The owner can post a comment through the API. |
| Comments and likes | Readable by polling. Comment webhooks need Advanced Access. |

## 1. Account type and API setup

**Confirmed**

- The API serves professional accounts only, meaning Business or Creator ([overview](https://developers.facebook.com/documentation/instagram-platform/overview)). Personal accounts get an error ([troubleshooting](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/eligibility-and-troubleshooting)).
- The app-creation guide says the connected account must be public ([create an app](https://developers.facebook.com/documentation/instagram-platform/create-an-instagram-app)).
- There are now three setups, not two. Meta recommends Unified Login for new integrations ([overview](https://developers.facebook.com/documentation/instagram-platform/overview)).
- "Newly created apps can't set up the Instagram API with Instagram Login." Existing integrations keep working with no end date announced ([migration guide, 11 Nov 2026](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-instagram-login/migration-guide)).

| | Unified Login | Instagram Login | Facebook Login |
| --- | --- | --- | --- |
| Open to a new app | Yes | **No** | Not stated; described as for existing Page-linked integrations |
| Facebook Page | No | No | **Yes** |
| Business portfolio | **Yes** | No | Depends on configuration |
| API host | `graph.facebook.com` | `graph.instagram.com` | `graph.facebook.com` |
| Token | Business Integration System User token | Instagram User token | Facebook User or Page token |
| Token lifetime | Set in the configuration; can be non-expiring | 60 days, refreshable | User about 60 days; long-lived Page token has no expiry date |
| Permission names | `instagram_*` | `instagram_business_*` | `instagram_*` plus Page permissions |
| Publish and comment | Yes | Yes | Yes |
| Delete a post | Not documented | No | **Yes** |

Sources: [overview](https://developers.facebook.com/documentation/instagram-platform/overview), [Unified Login](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login), [long-lived tokens](https://developers.facebook.com/documentation/facebook-login/guides/access-tokens/get-long-lived), [IG Media](https://developers.facebook.com/documentation/instagram-platform/reference/instagram-media).

**Recommendation (inference): Unified Login.** Of the two setups originally compared, Instagram Login would have been the simpler choice, but it is closed to new apps. Unified Login also needs no Page and can avoid a 60-day refresh job. Choose Facebook Login only if deleting posts from the site is a firm requirement, because that means keeping a Facebook Page.

Two things to know about Unified Login:

- `instagram_basic` and `instagram_manage_messages` are always included, so the token can also reach direct messages. The ads permissions are defaults and can be removed ([get started](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/get-started), [migration guide](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-instagram-login/migration-guide)). Treat the token as highly sensitive.
- Meta's Facebook Login for Business page calls this token type "Tech Providers only" and says the app's portfolio must be separate from the client's ([source](https://developers.facebook.com/documentation/facebook-login/facebook-login-for-business)). The Unified Login docs do not repeat this and document generating a token for your own account. One November 2026 walkthrough reports success for its own account with one portfolio (Secondary, [Procwire](https://procwire.com/blog/instagram-api-access-token-for-posting)). Test this early.

## 2. App Review, verification and public visibility

**Confirmed**

- "If your app only serves your Instagram professional account or an account you manage, Standard Access is all your app needs" ([overview](https://developers.facebook.com/documentation/instagram-platform/overview)). App Review is listed as not required for this case ([App Review](https://developers.facebook.com/documentation/instagram-platform/app-review)).
- Business Verification is not needed if only people with a role on the app use it ([business verification](https://developers.facebook.com/documentation/development/release/business-verification)).
- Standard Access works only for people with a role on the app ([access levels](https://developers.facebook.com/documentation/development/graph-api/overview/access-levels)). For Unified Login, the account is added as an **Instagram Tester** ([get started](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/get-started)).
- Data generated in Development mode, "such as test posts, can only be seen by role users", and becomes visible once the app is Live ([app modes](https://developers.facebook.com/documentation/development/build-and-test/app-modes)).

**Secondary: this does affect real Instagram posts**

- One project reported in October 2026 that its API posts on Facebook and Instagram were invisible to everyone without an app role. After going Live they became visible, including the earlier ones. App Review was not needed, only completed Basic settings ([GitHub issue](https://github.com/MerQify/cobrasmash/issues/39)). It used a Page token, not Unified Login.
- Postiz documents the same behaviour for Facebook posts ([Postiz](https://docs.postiz.com/self-host/providers/facebook)).
- Several tutorials say Development mode is enough for your own account. They do not address who can see the posts.

**Meta's docs conflict on going Live**

| Topic | One page says | Another says |
| --- | --- | --- |
| Do business apps have modes? | No, they "rely exclusively on access levels" ([release](https://developers.facebook.com/documentation/development/release)) | Unified Login docs refer to Development and Live mode ([get started](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/get-started)) |
| Is Business Verification needed to publish the app? | Yes ([create an app](https://developers.facebook.com/documentation/instagram-platform/create-an-instagram-app)) | "Not required to Go Live" ([basic settings](https://developers.facebook.com/documentation/development/create-an-app/app-dashboard/basic-settings)) |
| Is anything else needed? | Advanced Access to `public_profile` before a Facebook Login for Business app goes live ([FAQ](https://developers.facebook.com/documentation/facebook-login/facebook-login-for-business)) | Not mentioned in the Unified Login guide |

**Design consequence (inference):** plan to take the app Live, and make "visible while signed out" an acceptance test before building further. If the dashboard demands Business Verification at that point, setup will take longer.

## 3. Tokens

### Unified Login (recommended)

**Confirmed**

- Get one from the dashboard's **Generate token** button, which shows it once, or through the login flow: redirect with a code, then exchange the code on the server ([get started](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/get-started)).
- Expiry is chosen in the configuration ([authentication](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/authentication)). This token type defaults to never expiring ([Facebook Login for Business](https://developers.facebook.com/documentation/facebook-login/facebook-login-for-business)).
- It stops working if the app is removed from the portfolio or the account moves to another portfolio. Meta says to stop retrying and reconnect ([authentication](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/authentication)).
- `/me` is the system user, not the Instagram account. Get the account ID from `GET /me/assigned_instagram_accounts`.
- Token length varies, so store it in an unbounded column.

### Invalidation that applies to any setup

**Confirmed**

- An app with no logins, API calls or webhooks for 90 days may be made inactive, which **invalidates all its tokens** ([app states](https://developers.facebook.com/documentation/development/create-an-app/app-dashboard/app-states)).
- Removing the app also invalidates its tokens (same page). If Meta resets a leaked app secret, user grants are revoked ([basic settings](https://developers.facebook.com/documentation/development/create-an-app/app-dashboard/basic-settings)).
- Error 190 means a new token is needed. Subcode 460 is "Password Changed" ([error handling](https://developers.facebook.com/docs/graph-api/guides/error-handling)). That page covers the general Graph API. Unified Login tokens belong to the portfolio, not a person, so a password change may not affect them (inference).

**Design consequence (inference):** run a daily read-only check. It avoids the 90-day inactivity rule and finds a broken token before the next Thought is published. On error 190, pause Instagram Echoes and show "Reconnect".

### For reference: the other setups

- **Instagram Login:** the login flow gives a one-hour token, exchanged for a 60-day one. Dashboard tokens already last 60 days. Refresh when the token is at least 24 hours old and not yet expired; an expired token cannot be refreshed ([business login](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-instagram-login/business-login), [refresh](https://developers.facebook.com/documentation/instagram-platform/reference/refresh_access_token)).
- **Facebook Login:** a long-lived User token lasts about 60 days. A long-lived Page token derived from it has no expiry date but can be invalidated ([long-lived tokens](https://developers.facebook.com/documentation/facebook-login/guides/access-tokens/get-long-lived)).

## 4. What can be published

**Confirmed**, from [content publishing](https://developers.facebook.com/documentation/instagram-platform/content-publishing) and the [media reference](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-user/media) unless linked otherwise:

- Single images, videos, reels, stories and carousels. There is no text-only type, and `image_url` is required for images.
- Carousels hold up to 20 items. The [error reference](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/error-codes) still says 2 to 10, so staying at 10 or fewer is safer (inference). All images are cropped to match the first, with 1:1 as the default.

| Image rule | Value |
| --- | --- |
| Format | JPEG only; not PNG, WebP, MPO or JPS |
| File size | 8 MB maximum |
| Aspect ratio | 4:5 to 1.91:1 |
| Width | 320 to 1440 px; scaled to fit if outside |
| Colour | sRGB; others are converted |

- **Alt text:** `alt_text`, up to 1,000 characters, on single images and on images inside a carousel. Not on reels or stories.
- **Supplying the image:** by public URL only. Meta downloads it. The documented direct upload is for video. Use ASCII-only URLs.

**Not the same as the app:** the Instagram app reportedly accepts 3:4 (Secondary, [Help Center](https://help.instagram.com/1631821640426723)), but the API docs stop at 4:5. A 1080x1440 image should be rejected with error 36003.

**Design consequence (inference):** render branded images as sRGB JPEG at **1080x1350 (4:5)**, or 1440x1800 for the maximum width. Serve them from a stable public URL with no login, and keep them available until publishing finishes. Local development needs a tunnel or a public bucket. Put the Thought's text in `alt_text`, since it is otherwise locked in the image; text over 1,000 characters needs shortening.

## 5. Publishing sequence and safe retries

**Confirmed sequence**

1. `POST /{ig-user-id}/media` with `image_url`, `caption` and `alt_text`. Returns a container ID.
2. `GET /{container-id}?fields=status_code`. Continue when it is `FINISHED`.
3. `POST /{ig-user-id}/media_publish` with `creation_id={container-id}`. Returns the media ID.
4. `GET /{media-id}?fields=permalink,timestamp`. Store the link.

For a carousel, create one container per image with `is_carousel_item=true`, then a parent with `media_type=CAROUSEL`, `children` and `caption`, and publish the parent.

| `status_code` | Meaning |
| --- | --- |
| `IN_PROGRESS` | Still processing |
| `FINISHED` | Ready to publish |
| `PUBLISHED` | Already published |
| `ERROR` | Failed; `status` holds the subcode |
| `EXPIRED` | Not published within 24 hours |

- Meta recommends checking about once a minute for at most five minutes ([content publishing](https://developers.facebook.com/documentation/instagram-platform/content-publishing)).
- Publishing too early returns error 9007 / 2207027 ([error codes](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/error-codes)).
- A publish can succeed **without its caption**. Since 28 September 2026 the response may include `config_issue: CAPTION_NOT_ATTACHED` ([media publish](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-user/media_publish), [changelog](https://developers.facebook.com/documentation/instagram-platform/changelog)).

**Avoiding double posts**

Meta documents no idempotency key and does not say what happens if the same container is published twice. One developer reports `media_publish` returning 403 although the post went out, with retries creating duplicates (Secondary, [dev.to](https://dev.to/justjinoit/instagram-graph-api-lies-to-you-3-things-that-broke-my-automation-12n2)).

Suggested approach (inference):

1. Keep one Echo record per Thought and network, with a unique constraint, and process it one job at a time.
2. Save the container ID **before** calling `media_publish`.
3. After a timeout or unclear error, never create a new container first. Check the saved container:
   - `PUBLISHED`: do not publish again. Find the post through `GET /{ig-user-id}/media`, matching on time and caption. The container has no documented field for the media ID.
   - `FINISHED`: check recent media, wait briefly, then retry with the **same** container.
   - `IN_PROGRESS`: keep waiting.
   - `ERROR` or `EXPIRED`: check recent media, then create a new container.
4. If it is still unclear, mark the Echo "needs checking" and let the owner decide. A missing Echo is easier to fix than a duplicate.
5. On `CAPTION_NOT_ATTACHED`, mark the Echo published with a warning. Do not retry.

## 6. Captions, links and truncation

- **Confirmed:** 2,200 characters, 30 hashtags and 20 @ tags. @mentioned users are notified on publishing. Captions go on the carousel, not its children ([media reference](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-user/media)).
- **Links (Secondary):** URLs in captions normally show as plain text. In March 2026 Meta confirmed a test of clickable caption links for some Meta Verified subscribers, reportedly limited to 10 a month ([Engadget](https://www.engadget.com/social-media/meta-is-testing-clickable-links-in-instagram-captions-for-verified-subscribers-184555406.html)). We found no wider rollout and no API support.
- **Truncation (unofficial):** vendor blogs put the cut-off in the feed at about 125 characters. Instagram publishes no figure ([Sendible](https://www.sendible.com/insights/instagram-character-limit)).

**Design consequence (inference):** put the point in the first 125 characters or so. Do not rely on a link back to the Thought: print a short, readable address on the image or in the caption, and link the site from the profile.

## 7. Rate limits

**Confirmed, with a conflict**

- The content publishing guide says 100 API posts per rolling 24 hours, but its carousel section says 50 ([source](https://developers.facebook.com/documentation/instagram-platform/content-publishing)). The [media publish](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-user/media_publish) and [limit](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-user/content_publishing_limit) references also say 50. A carousel counts as one.
- `GET /{ig-user-id}/content_publishing_limit?fields=config,quota_usage` returns the account's real limit and usage.
- 400 containers per rolling 24 hours ([media reference](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-user/media)).
- General calls: 4,800 x the account's impressions in the last 24 hours ([overview](https://developers.facebook.com/documentation/instagram-platform/overview)). Behaviour at zero impressions is not stated, so poll sparingly.

None of these should matter for a personal site.

## 8. Editing and deleting

**Editing: not supported.** The only documented update to a published post is turning comments on or off ([IG Media](https://developers.facebook.com/documentation/instagram-platform/reference/instagram-media)). The owner can edit a caption in the Instagram app (Secondary, [Help Center](https://help.instagram.com/1490745927855762)).

**Deleting: supported since 3 December 2025, with limits.** Older advice that the API cannot delete posts is out of date.

- `DELETE /{ig-media-id}` covers posts, stories, reels and whole carousels, but not single carousel items ([changelog](https://developers.facebook.com/documentation/instagram-platform/changelog)).
- "This api only supports Instagram API with Facebook login only." It needs `instagram_manage_contents` and access to the linked Page ([IG Media](https://developers.facebook.com/documentation/instagram-platform/reference/instagram-media)).
- That permission is described as for accounts "linked to a Facebook Page" ([permissions](https://developers.facebook.com/documentation/development/permissions)), and is absent from the [Unified Login list](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/permissions), which says it is not exhaustive.

**Design consequence (inference):** editing or deleting a Thought should not promise to change its Instagram Echo. Show "Open on Instagram to edit or delete". A small test could show whether Unified Login tokens can delete.

## 9. Follow-ups

**Confirmed**

- `POST /{ig-media-id}/comments?message=...` adds a comment to the owner's own post. It needs `instagram_manage_comments` and is listed for all three setups ([comments](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-media/comments)).
- Replies use `POST /{comment-id}/replies` and go one level deep ([replies](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-comment/replies)).
- Comments can be deleted or hidden, but there is no documented edit ([moderation](https://developers.facebook.com/documentation/instagram-platform/comment-moderation)).

We found no way to pin a comment, and no native thread or linked-post feature. A follow-up is therefore either a comment, which is easy to miss, or a new post (inference). Comments carry the same double-post risk as publishing.

## 10. Reading comments and likes later

**Confirmed**

- `like_count` and `comments_count` are fields on the media object ([IG Media](https://developers.facebook.com/documentation/instagram-platform/reference/instagram-media)). `like_count` is a number; we found no endpoint listing who liked a post.
- `GET /{ig-media-id}/comments` returns up to 50 top-level comments per request, newest first. Request `replies` explicitly, and `username`, `text` and `timestamp` as fields ([comments](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-media/comments), [IG Comment](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-comment)).
- Insights such as views, reach, saves and shares need `instagram_manage_insights`, which is not in the default configuration ([insights](https://developers.facebook.com/documentation/instagram-platform/insights)).
- Comment webhooks require **Advanced Access** and a published app ([webhook setup](https://developers.facebook.com/documentation/instagram-platform/webhooks/setup)). Advanced Access means App Review and Business Verification.

**Design consequence (inference):** poll for comments and likes instead of using webhooks.

## 11. Owner's setup checklist

Steps follow Meta's [Unified Login guide](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/get-started) unless noted. Dashboard labels may change.

**Accounts**

1. [ ] Switch the Instagram account to Business or Creator, and set it to public.
2. [ ] Register as a Meta developer, using a Facebook account.
3. [ ] Create or choose a Meta business portfolio, and make sure it contains the Instagram account. Every professional account already has a portfolio, according to the [migration guide](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-instagram-login/migration-guide), so check there first. An account moved to another portfolio needs a new token.

**App**

4. [ ] Create an app with the use case **Manage messaging & content on Instagram**, owned by the portfolio. Avoid Meta brand names in the app name.
5. [ ] Open **Use cases > Customize > API setup with Unified login**.
6. [ ] Create a configuration. Keep `instagram_basic`, `instagram_manage_messages` (required), `instagram_content_publish` and `instagram_manage_comments`. Remove the ads permissions. Add `instagram_manage_insights` only if wanted.
7. [ ] In the preview, confirm the token type is system user and check its expiry. Select **Use this configuration**.

**Token**

8. [ ] Under **Generate access tokens**, add the Instagram account as an **Instagram Tester**.
9. [ ] On instagram.com, accept it: **Settings > Website permissions > Apps and websites > Tester Invites**.
10. [ ] Select **Generate token**, choose the portfolio and account, and copy the token. It is shown once.
11. [ ] Store the token and app secret as production secrets, never in the repository.
12. [ ] Fetch and store the account ID from `GET /me/assigned_instagram_accounts`.

**Go Live**

13. [ ] Complete **App settings > Basic**: privacy policy URL, terms URL, data deletion URL, icon (1024x1024), category, contact email and app purpose ([basic settings](https://developers.facebook.com/documentation/development/create-an-app/app-dashboard/basic-settings)). The site needs public pages for these.
14. [ ] Publish the app, or switch it to Live. Do not request App Review or Advanced Access unless the dashboard blocks publishing without it.

**Prove it works**

15. [ ] Publish one test image through the API.
16. [ ] Check it **signed out** and from an account with no role on the app.
17. [ ] Post a test comment, then read the comment and like counts.
18. [ ] Delete the test post in the Instagram app.

Only if deleting through the API is required: use Facebook Login instead, link a Facebook Page to the account, and add `instagram_manage_contents` and the Page permissions.

## 12. Not confirmed

1. Whether Development-mode posts made with a **Unified Login** token are hidden from the public. Meta's general rule and one Page-token report say yes.
2. Whether the app can go Live without Business Verification or Advanced Access to `public_profile`. Meta's pages disagree.
3. Whether one portfolio can own both the app and the Instagram account. One walkthrough says yes; Meta's general page suggests no.
4. Whether `DELETE` works with a Unified Login token. The docs say Facebook Login only.
5. Whether new apps can still set up Facebook Login for Instagram.
6. What happens if the same container is published twice, and whether a failed response can hide a success. No official statement.
7. Whether the daily limit is 50 or 100. Query the account to find out.
8. Whether a password change invalidates a Unified Login token.
9. Help Center statements on links, caption editing and 3:4 images, because those pages require a login.
10. The caption cut-off of about 125 characters, which is unofficial.

A one-hour spike covering checklist steps 4 to 18 would settle items 1, 2, 3 and 7, and item 4 if a `DELETE` call is added.

API version when researched: v27.0, released 4 November 2026 ([Graph API changelog](https://developers.facebook.com/documentation/development/graph-api/changelog)).
