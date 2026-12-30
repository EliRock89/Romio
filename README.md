# Irie Stream

A Stremio add-on client for Roku, written in BrightScript / SceneGraph.
Browse catalogs, view details, pick streams, and play — using the same
add-ons you use in Stremio, because it speaks the public Stremio add-on
protocol.

The channel ships with **Cinemeta** pre-installed, so it works out of the
box with free catalogs and metadata. Add your other add-ons (for example
Torrentio) from the in-app Add-ons screen — or **sign in to your Stremio
account** (see below) and your add-ons and library come down from the
account automatically, exactly like the official apps.

> The channel name lives in exactly one place: the `title=` line of the
> `manifest` file. Change it there and rebuild the zip to rename the app.

## What it does (v2.1)

- **Sign-in freeze fixed (v2.1)** — the first hardware run of v2 froze
  on the account screen right after the phone confirmed sign-in: the
  remote went dead and the screen never changed. v2.1 hardens that
  whole path — every account/library/catalog response is type-checked
  before its fields are read (an unexpected payload shape used to
  throw inside a UI callback and wedge the screen), the library sort
  is capped before it runs (it previously sorted the entire account
  library with an O(n²) sort on the UI thread), navigation back to
  Home after sign-in is deferred out of the network callback, and the
  QR poster falls back to a second QR image source if Stremio's own
  QR image fails to load. Any failure in account sync now lands on a
  responsive Home screen with the cached/local add-ons. v2.1 is
  validated statically only (compiler + XML checks); it has not yet
  been run on a Roku.
- **Stremio account sign-in** — the **Sign in** button on Home opens the
  account screen, with the same sign-in the official TV apps use:
  **Stremio Link**. The screen shows a QR code and a 4-character code;
  you scan it (or open link.stremio.com and type the code), sign in on
  your phone, and the TV signs itself in. Your password never touches
  the TV. Email + password sign-in and pasting an existing auth key are
  offered on the same screen for anyone who prefers them. Only the
  session authKey is stored on the Roku — never a password.
- **Account sync** — while signed in, Home uses the add-ons installed
  on your Stremio account (fetched from Stremio's servers, so a
  configured add-on like Torrentio arrives with its configuration
  intact), and your **Continue Watching** and **My Library** rows appear
  first, newest first, read from your account library.
- **Home** — one poster row per add-on catalog.
- **Details** — poster, backdrop, year, runtime, rating, description;
  episode list for series.
- **Streams** — asks every installed add-on that offers streams and lists
  them all. Direct-link streams play; torrent entries are greyed out
  (see "Playback rules" below).
- **Player** — fullscreen playback with standard Roku trick-play, plus
  best-effort subtitle attachment when an add-on returns subtitles.
- **Search** — searches add-on catalogs that declare search support.
- **Add-ons** — list, add (by manifest URL, validated before saving), and
  remove add-ons. This is the local list, used when you are signed out;
  the list persists in the Roku registry.

Signing out (Account screen → Log out) returns Home to the local
add-on list. If Stremio's servers can't be reached while signed in, the
last synced account add-ons are used from a local cache.

How the account protocol works — and which parts of Stremio are
closed-source — is documented in
[docs/stremio-account-research.md](docs/stremio-account-research.md).

## Playback rules (read this)

A Roku can only play **direct links** (MP4/MKV over HTTP, HLS, DASH).
It cannot play torrents — there is no torrent client in Roku OS.

- A stream entry with a `url` plays.
- A stream entry that is only an `infoHash` / magnet is shown greyed with
  a **NEEDS DEBRID** badge and does nothing when selected.
- Add-ons configured with a **Real Debrid** key return direct `url`
  streams — those are the playable ones. This is how Torrentio is meant
  to be used with this channel.

## Install (Developer Mode sideload)

You need a computer or phone on the same Wi-Fi network as the Roku.

1. **Enable Developer Mode on the Roku.** With the Roku remote press:
   **Home ×3, Up ×2, Right, Left, Right, Left, Right**
   Accept the agreement, set a developer password, and let the Roku
   restart. Note the IP address it shows (for example `192.168.1.50`).
2. **Download the channel zip** — `IrieStream-v2.1.zip` (see "Building"
   below if you want to make it yourself). Do **not** unzip it.
3. **Open the installer.** In a browser, go to `http://YOUR_ROKU_IP`
   and sign in with the username `rokudev` and the password you chose.
4. **Upload.** Click **Upload**, choose the zip, then
   **Install with zip**. The channel launches when installation finishes.
5. **Updating later:** repeat steps 3–4 with the new zip. Your add-on
   list is kept (it lives in the registry, not in the zip).

> **One dev channel at a time.** Roku allows only a single
> developer-sideloaded channel. Installing another dev channel replaces
> this one, and reinstalling this one replaces it back.

## Adding Torrentio (or any add-on)

**Easiest: sign in.** If Torrentio is already installed on your Stremio
account, just sign in on the account screen (Home → Sign in) — it syncs
down with its configuration, no URL handling at all.

By hand (used when signed out):

1. On a phone or computer, open the add-on's **configure page** (for
   Torrentio, its website's configure screen).
2. Choose **RealDebrid** as the debrid provider and paste **your** Real
   Debrid API key. (Your key stays on that page and inside the manifest
   URL it generates — never put it in this repo or share the URL.)
3. Click **Copy Link** instead of Install. You want the manifest URL —
   it ends in `/manifest.json`.
4. On the Roku, open **Irie Stream → Add-ons → "+ Add add-on..."** and
   type or paste that URL on the keyboard screen, then choose **Add**.
   The channel fetches and validates the manifest before saving it.

## Building the zip yourself

From the project root:

```sh
zip -r IrieStream-v2.1.zip manifest source components images
```

The zip must have `manifest`, `source/`, `components/`, and `images/` at
its root — not wrapped in a folder.

## Development / validation

There is no Roku in the build environment, so the code is validated
statically:

```sh
npm install brighterscript   # dev-only, not shipped in the zip
npx bsc                      # parse + validate + transpile check
```

v2.1 passes `brighterscript` with zero errors, and every
`components/*.xml` passes an XML well-formedness check. The Stremio Link
endpoints used by the account screen were additionally verified live
against link.stremio.com during development (create + pending-read
response shapes; see the research doc).

## Artwork

The channel icon and splash screens in `images/` are simple generated
placeholders (dark background, app name, play mark). Swap in your own
PNG/JPG at the same sizes and filenames:

| File | Size |
| --- | --- |
| `images/icon_focus_fhd.png` | 540 × 338 |
| `images/icon_focus_hd.png` | 336 × 210 |
| `images/icon_focus_sd.png` | 248 × 140 |
| `images/splash_hd.jpg` | 1280 × 720 |
| `images/splash_sd.jpg` | 720 × 480 |

## Deliberately not in v2.1

- No torrent/magnet playback (impossible on Roku — see above).
- The account library is **read-only**: Continue Watching / Library are
  displayed, but watching something here does not write progress back
  to the account (no `datastorePut`), and there is no add/remove-library
  or mark-watched. No Trakt.
- No Facebook login on the Roku itself — Stremio's API takes a Facebook
  token, but getting one needs Stremio's own Facebook OAuth flow in a
  browser. Facebook-created accounts can still sign in here through
  Stremio Link, because the sign-in happens on the phone at
  link.stremio.com, which offers Facebook sign-in.
- No `bingeGroup` auto-advance (Stremio auto-picks the matching stream
  for the next episode; here you pick each stream yourself), and no
  `proxyHeaders` support (streams that require custom request headers
  may fail; ordinary direct links are unaffected).
- Catalogs load their first page only (the protocol's `skip` paging is
  documented in the research doc but not implemented), and add-on
  requests run one at a time for determinism.
- Subtitles: a single best track (English preferred) is attached;
  no subtitle picker.

## Layout

```
manifest                  channel metadata (name lives here)
source/main.brs           entry point / message loop
components/
  MainScene.*             screen stack + navigation
  HomeScreen.*            catalog rows (+ account library rows)
  DetailsScreen.*         title details + episode list
  StreamsScreen.*         stream picker
  PlayerScreen.*          Video playback + subtitles
  SearchScreen.*          catalog search
  AddonsScreen.*          add-on management (local list)
  LoginScreen.*           Stremio account sign-in (Link QR, email, key)
  PosterCard.*            poster item renderer
  StreamItem.*            stream row renderer
  tasks/HttpTask.*        background HTTP GET (Task node)
  tasks/ApiTask.*         background HTTP GET/POST for the account APIs
  common/Utils.brs        registry storage + protocol helpers
docs/                     protocol research notes
images/                   channel art (placeholders)
```
