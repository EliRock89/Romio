# Stremio account research — what Stremio's own code actually does

Researched 2026-12-30 from Stremio's public GitHub organisation
(github.com/Stremio) before writing the Irie Stream v2 account features.
Every mechanism below names its source. Where a piece of Stremio is
closed-source, that is stated plainly instead of guessed.

## 1. The account API (api.strem.io)

Stremio's own client library is **Stremio/stremio-api-client**
(`apiClient.js`, `apiStore.js`). It defines the whole account protocol:

- Every call is `POST https://api.strem.io/api/<method>` with a JSON body.
  The body always carries `authKey` (the session key) merged with the
  method's params. The response is `{ result: ... }` on success or
  `{ error: ... }` on failure (`apiClient.js`, `ApiClient.request`).
- The session credential is the **authKey**: a bearer string returned by a
  login call and then sent with every request. Clients store the authKey,
  never the password, after login (`apiStore.js`, `userChange`).

### Login methods that exist (`apiStore.js`)

| Client method | RPC method | Params | Returns |
| --- | --- | --- | --- |
| `login()` | `login` | `{ email, password }` — or `{ fbLoginToken }` for Facebook-created accounts (see `APIStore.login` in the package README) | `{ authKey, user }` |
| `loginWithToken()` | `loginWithToken` | an external auth token | `{ authKey, user }` |
| `authWithApple()` | `authWithApple` | Apple identity token | `{ authKey, user }` |
| `register()` | `register` | `{ email, password }` | `{ authKey, user }` |
| `logout()` | `logout` | `{ authKey }` | — |
| `pullUser()` | `getUser` | `{ authKey }` | the `user` object (`_id`, `email`, ...) |
| `pushUser()` | `saveUser` | the user object | — |

So: email/password authenticate and Facebook-token authenticate both
exist server-side. The Facebook path needs a Facebook OAuth token issued
to Stremio's own Facebook app by a browser/app flow — there is no way for
a Roku channel to obtain one, so on Roku the usable Stremio-API logins
are email/password and a pasted authKey. (Irie Stream v2 implements
those two, plus the link flow in §2.)

## 2. QR / device login — YES, it exists: "Stremio Link"

The official TV apps do **not** ask for a password on the TV. They use a
link service hosted at **link.stremio.com**:

- Stremio's own repo **Stremio/stremio-account-link-ui** is described by
  Stremio as *"UI for linking accounts (in order to pass data) to TV
  apps"*. Its page copy reads: *"To link your account, please enter the
  4-character code displayed on your app."* That repo is the phone-side
  page: the user enters the code, signs in with their Stremio account,
  and the service attaches their authKey to the code.
- The TV-app side and the link backend are **not open source** — no repo
  in the Stremio org contains the create/read implementation. The
  device-side protocol below is therefore documented from the service's
  public behaviour and from independent open-source clients that
  implement it against the production service:
  - `Sonicx161/AIOManager`, `src/api/stremio-link.ts`
  - `iamneur0/syncio`, `client/lib/invite-api.ts`,
    `server/routes/invitations.js`
  - `ellite/scrob`, `backend/core/stremio.py`

### Device-side protocol (as implemented by those clients)

1. **Create a code**
   `GET https://link.stremio.com/api/v2/create?type=Create`
   → `{ result: { success: true, code: "<4-char code>", link: "<URL>",
   qrcode: "<QR image>" }, error: null }`.
   `link` is the URL the QR code encodes (it opens the link page with the
   code attached); `qrcode` is a ready-made QR image for that link.
2. **User confirms on a phone/computer**: opens `link` (or goes to
   link.stremio.com and types the code) and signs in with their Stremio
   account.
3. **Poll for the authKey**
   `GET https://link.stremio.com/api/v2/read?type=Read&code=<code>`
   - still waiting → `{ error: { code: 101, ... } }`
   - user has signed in → `{ result: { authKey: "<session key>" } }`
   - code expired → HTTP 404 / 410 (or an error saying so)
   Poll roughly every 3 seconds; codes live about 5 minutes.
4. The device stores the returned **authKey** and uses the api.strem.io
   calls from §1/§3/§4 from then on. No password ever touches the TV.

An older v1 shape of the same service (`/api/create`, `/api/read`,
without `/v2`) appears in `aliyss/syncribullet`,
`src/components/forms/stremio-login.tsx`; v2 is what current clients use.

**Verified live on 2026-12-30** (one create + one read against the
production service, for the Irie Stream v2 build):

- Create returned
  `{"result":{"success":true,"code":"<4 chars>","link":"https://link.stremio.com/<code>","qrcode":"https://link.stremio.com/qr?data=<url-escaped link>"}}`
  — so `qrcode` *is* a directly loadable image URL, and `link` is
  `https://link.stremio.com/<code>`.
- Reading that fresh, unclaimed code returned HTTP 200 with
  `{"error":{"code":101,"message":"Invalid or expired token"}}` —
  error **101 means "still waiting"** (its message text is misleading;
  key on the numeric code). Two independent clients
  (AIOManager `stremio-link.ts`, scrob `stremio.py`) both rely on this
  same contract: pending = HTTP 200 + error 101; expiry surfaces as
  HTTP 404/410.

**Conclusion:** a faithful QR login *can* be built in BrightScript —
create, display QR + code, poll read, store authKey. That is exactly
what Irie Stream v2 does. The one adaptation: if the service's
`qrcode` value is not a directly loadable image URL, the channel
generates the QR image for `link` itself via a public QR-image API.

## 3. The account's add-on collection

From `apiStore.js` (`pullAddonCollection` / `pushAddonCollection`):

- `POST /api/addonCollectionGet` with `{ authKey, update: true,
  addFromURL: [] }`
  → `{ result: { addons: [ <descriptor>, ... ], lastModified: ... } }`
- `POST /api/addonCollectionSet` with `{ authKey, addons: [...] }`
  replaces the collection.

A **descriptor** carries `transportUrl` (the add-on's base URL — the
manifest lives at `<transportUrl>/manifest.json`), the add-on's full
`manifest` object, and `flags`. Because the collection is stored on the
account, a configured add-on (e.g. Torrentio whose Real Debrid key is
baked into its configured transport URL by Torrentio's configure page)
arrives with its configuration intact — the client never sees or handles
the debrid key itself.

## 4. Library and continue watching (the datastore)

The library lives in Stremio's generic datastore, collection
**`libraryItem`**. Method shapes (implemented against the production API
by `ellite/scrob`, `backend/core/stremio.py`, matching the calls
stremio-core makes):

- `POST /api/datastoreMeta` `{ authKey, collection: "libraryItem" }`
  → `result` is a list of `[_id, lastModified]` pairs (used by
  stremio-core for incremental sync).
- `POST /api/datastoreGet` `{ authKey, collection: "libraryItem",
  ids: [...], all: true }` → `result` is the array of library items
  (`ids: []` + `all: true` fetches everything).
- `POST /api/datastorePut` `{ authKey, collection: "libraryItem",
  changes: [...] }` → `{ result: { success: true } }` (writes; Irie
  Stream v2 is read-only and does not call this).

### LibraryItem shape

From **Stremio/stremio-core**, `src/types/library/library_item.rs`:

```
_id, name, type, poster, posterShape, removed, temp, _ctime, _mtime,
state: {
  lastWatched, timeWatched, timeOffset, overallTimeWatched,
  timesWatched, flaggedWatched, duration,
  video_id,            // note: snake_case in the JSON, unlike the rest
  watched,             // serialised watched-episodes bitfield
  noNotif
},
behaviorHints: { defaultVideoId, featuredVideoId, hasScheduledVideos, ... }
```

### Continue Watching rule (same file, `is_in_continue_watching`)

An item belongs in Continue Watching iff:

```
type != "other"  AND  (!removed OR temp)  AND  state.timeOffset > 0
```

Stremio presents both Continue Watching and the Library newest-first
(by `_mtime`). The Library proper is the items with `removed == false`.
Progress shown on a card is `state.timeOffset / state.duration`.

## 5. Add-on protocol details v1 glossed over

From **Stremio/stremio-addon-sdk** docs:

- **Catalog pagination** (`docs/api/requests/defineCatalogHandler.md`):
  catalogs page via the `skip` extra — requests look like
  `/catalog/{type}/{id}/skip=100.json`; the standard page size is 100
  and returning fewer than 100 items means the catalog is exhausted.
  Extra props travel as one extra path segment of `name=value` pairs
  (also how `search=...` is passed, which v1 does use).
  *v2 status: documented here; Irie Stream still loads the first page
  only, as v1 did — recorded in the README's "deliberately not" list.*
- **Stream `behaviorHints`** (`docs/api/responses/stream.md`):
  - `notWebReady` — the URL needs non-web handling (plain HTTP or
    non-MP4); on Roku the Video node still plays many of these
    directly, so v2 keeps v1's rule (a stream with a `url` is
    playable) rather than greying these out.
  - `bingeGroup` — Stremio auto-selects the same-group stream for the
    next episode when binge watching. *Not implemented in v2* (no
    auto-advance playback exists in the channel yet).
  - `proxyHeaders` — headers the client must send when fetching the
    stream (requires `notWebReady: true`). *Not implemented in v2*:
    streams that truly need custom headers may fail in the Roku Video
    node; ordinary direct links are unaffected.
  - `videoHash` / `videoSize` / `filename` — hints passed to subtitle
    add-ons; v1/v2 fetch subtitles by item id only.
- **Manifest `behaviorHints`** (`docs/api/responses/manifest.md`):
  `configurable` / `configurationRequired` mark add-ons that need user
  configuration on their own `/configure` page (Torrentio is the
  canonical example — which is why its configured URL must come from
  the account or its configure page, never from inside this channel).
  Manifest resource entries may also be objects
  (`{ name, types, idPrefixes }`) restricting a resource to certain
  types/IDs; v1 checks resource *names* only. *v2 status: unchanged —
  name-level check, noted here so the simplification is on record.*

## 6. What is NOT possible / does not exist

- **No Stremio source code can be "copied" to Roku.** stremio-core is
  Rust, stremio-web is JavaScript/React; Roku runs only
  BrightScript/SceneGraph. The official apps are a spec to rebuild
  against, not code that can be ported mechanically. (Licences aside,
  the code physically cannot execute on Roku.)
- **No Facebook login on Roku** — see §1: the API accepts a Facebook
  token, but obtaining one requires Stremio's own Facebook OAuth app
  flow in a browser; a sideloaded Roku channel has no legitimate way to
  run it. Accounts created via Facebook can still be used through the
  §2 link flow, because the sign-in happens on the phone at
  link.stremio.com, which does offer Facebook sign-in.
- **No torrent playback on Roku** (unchanged from v1): streams without
  a direct `url` (infoHash/magnet, `ytId`, `externalUrl`) cannot be
  played by the Roku Video node; debrid-configured add-ons are what
  turn them into direct links.
- The link backend and the TV apps themselves are closed source; §2's
  protocol is documented from the service's observed public behaviour
  and independent clients, not from Stremio source.
