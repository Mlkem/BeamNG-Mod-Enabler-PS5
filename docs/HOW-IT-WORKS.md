# How it works

Notes from adding mods and the mod repository to BeamNG.drive on a PS5
(title `PPSA30451`, version `01.041.002`, game build `0.41.0.0`). Everything
below was checked on the console unless noted.

## 1. Backport overlay instead of repacking

The game package is about 15.6 GB, so instead of modifying it, files are placed
in a ShadowMount+ backport overlay:

```
/data/homebrew/backports/PPSA30451/<path inside the game>
```

Such a file is used instead of the original. `overlay/game/` in this
repository is that tree.

| File | Change |
| --- | --- |
| `game/startup.ini` | `UserPath = /data/beamng/user` |
| `game/ui/ui-vue/dist/rt-modules.js` | Mods button visible in the console menu |
| `game/ui/entrypoints/main/main.css` | focus ring for clipped Material elements |
| `game/ui/modules/modmanager/modmanager.js` | hidden tab copies skipped by the controller navigation, tab bar switches on a move along it, mod list refresh |

## 2. Writable user folder

The console build keeps its user folder on a read-only mount. `startup.ini`
accepts a `UserPath`, and ShadowMount+ exposes the homebrew data partition as
`/data` inside the game's sandbox. With `UserPath = /data/beamng/user` the game
has a normal writable profile under `/data/beamng/user/current/`, and the
stock mod manager scans `<user>/mods/*.zip` and mounts them as on PC. Activate,
deactivate and unpack work unchanged.

## 3. Mods button in the main menu

The console menu runs in "simple menu" mode. In the compiled Vue bundle
(`rt-modules.js`) the buttons are gated by:

```js
($setup.repoEnabled && !$setup.isSimpleMenu)   // Repository
(!$setup.isSimpleMenu)                         // Mods
```

`tools/patch-ui.ps1` replaces the first with `(false)` (the stock repository
needs a login) and the second with `(true)`. Each pattern must occur exactly
twice, otherwise the script stops, so a game update cannot go unnoticed.

## 4. Controller navigation

The mods screens are the AngularJS / Angular Material UI. Controller input
comes from the Vue UI's navigation service (`window.bridge.uiNavService`), which
moves DOM focus between elements and sets a `focus-visible` class.

- Focus moves correctly between tiles, the tab bar and rows.
- The stock indicator is `.focus-visible::before` in `main.css`: a 3 px orange
  border 5 px outside the element. `md-tab-item`, `md-grid-tile`,
  `md-list-item` and `md-card` have `overflow: hidden`, so the border is
  clipped away. Measured on the console: focused tab has `outline: none`, no
  shadow, no background change.
- Tabs only switch on click.

The overlay draws the focus ring inside each control and skips Material's
hidden tab copies. Moving along the tab bar switches tabs. Moving up from a
tile lets the player focus the bar without switching screens. The index builder
omits Automation exports (category 16), so the patch uses the Automation
tab's existing `ng-if` to omit it before Material lays out the buttons.

Confirming a search field opens the native keyboard. Applying text dispatches
an input event and submits the Repository form. Local Mods filters as the
model changes. Cancel leaves the previous query intact.

While a Mods picker is open, Circle calls `$mdSelect.hide()` and returns
focus to the field. A route change closes the picker before view destruction,
blurs text input to release typing mode and discards pending keyboard replies
and focus callbacks. This prevents a full-screen backdrop from blocking
controller navigation after the player returns to the main menu.

## 5. Repository without login

### What the game does

| UI | Lua (`core/repository.lua`) | Server |
| --- | --- | --- |
| list, search, filter, sort, page | `requestMods` | `POST s1/v4/getMods` |
| details | `requestMod` | `GET s1/v4/getMod/<tagid>` |
| subscribe | `modSubscribe`, then download | `POST s2/v4/modSubscribe/<tagid>` |
| unsubscribe | `modUnsubscribe` | `POST s2/v4/modUnsubscribe/<tagid>` |
| check for updates | `core_modmanager.checkUpdate` | `POST s2/v4/modSync` |

`core_online.downloadURL` does nothing while
`Engine.Online.isAuthenticated()` is false, which it always is on the console.

### Findings

- `s1/v4/getMods` and `s1/v4/getMod/<id>` return `403` without an account
  token. The token comes from the platform store login (Steam, PSN, Xbox). The
  PS5 build cannot sign in to PSN at all:
  `PlayStation5OnlineServiceProvider: Failed to authenticate: -0x7fbefec3`.
  This cannot be fixed from inside the game.
- `s2/v4/*` return `404` without a token.
- The download endpoint needs no login:
  `GET s1/v4/download/mods/<tagid>/<version>/<filename>` answers `302` to a
  signed Cloudflare R2 URL, which the game follows. The zip is the original
  file and contains `mod_info/<ID>/info.json`, so the mod manager registers it
  by repository id. Checked: a downloaded mod shows title, version and id and
  is active.
- `.../<tagid>/<version>/icon.jpg` is served the same way. The UI loads icons
  from `https://api.beamng.com` directly.
- The game's HTTP client (`SecureComm.apiCall`) always prefixes
  `https://api.beamng.com/`. It cannot reach other hosts.
- BeamNG sends no CORS headers, so UI JavaScript cannot read the forum or CDN.
- The resource pages on `www.beamng.com/resources/` are public. The "Unique ID"
  on a page (e.g. `M6HC5J9SV`) is the in-game `tagid`. The
  `download?version=<id>` link carries the repository version, and following it
  (a browser User-Agent is required) reveals the file name, which the author
  chooses and which cannot be derived otherwise. Old versions are removed from
  the CDN, so only the current version can be resolved.
- The forum categories use the same ids as the game (3 Land, 8 Scenarios,
  9 Terrains/Levels/Maps, 12 Skins, ...).
- The forum blocks an address that fetches a few hundred pages quickly (TCP
  connect timeout on port 443 for about an hour). The index builder limits
  itself to one request per 400 ms and caches results.

### The `ps5repo` mod

`src/ps5repo` is a normal mod zip with:

- `lua/ge/extensions/ps5repo.lua`
- `ps5repo/index.json`, the list built by `tools/build-repo-index.mjs`

On load the extension replaces the repository functions on
`extensions.core_repository` and `core_modmanager.checkUpdate`, and makes
`Engine.Online.isAuthenticated` return `true` (a plain Lua table, read only
by Lua) so downloads work.

### Building the mod list

`node tools/build-repo-index.mjs` walks the public pages on
www.beamng.com and writes `index/repo-index.json`. Already resolved mods are
kept in `index/.cache/`, so a second run only fetches new ones. The forum
blocks an address for about an hour after a few hundred quick requests, so
the default rate is one request every 400 ms; a full run takes several
hours.

The same script runs on GitHub every Monday, or by hand: Actions > "Build mod
index" > Run workflow. The run publishes `index/repo-index.json` and its build
date `index/repo-index.json.stamp` to `main`. `tools/build-mods.ps1` packs the
current list into `prebuilt/ps5repo.zip`, so a fresh install lists all mods
without a download.

| Function | Behaviour |
| --- | --- |
| `requestMods(query, order_by, order, page, categories)` | filters and sorts the list, 12 per page, emits `ModListReceived` with the server's fields |
| `requestMyMods` | same, installed mods only |
| `requestMod(tagid)` | emits `ModReceived` for the details page |
| `modSubscribe(tagid)` | queues the download from the official endpoint; progress through `downloadStatesChanged`, result through `ModDownloaded` |
| `modUnsubscribe(tagid)` | deletes the mod |
| `checkUpdate()` | compares list versions with the installed `resource_version_id` and queues newer ones |

The Repository starts with an empty category array, which includes every
category. A non-empty array matches any selected category. Sorting runs before
pagination. The shortcut buttons send `1` for descending order, while the
direction toggle sends `asc` or `desc`. The index stores whole-star ratings.
Equal ratings use higher downloads first, then case-insensitive title and
repository ID to keep page boundaries consistent.

Run `lua dev/tests/repository.lua` from the project root to check the list
functions with offline fixtures.

Downloads use the stock `core_online.apiCall` with the stock progress events,
so the UI shows its usual indicators. Auto-mounting is disabled during a
download and enabled again afterwards, as in the stock code.

### Mod list refresh

Lua cannot fetch from GitHub, but the UI (Chromium) can: raw.githubusercontent.com
sends CORS headers. When the Repository tab is opened, the UI asks the
extension whether the last refresh is older than 24 hours
(`indexRefreshDue`, timestamp kept in `<user>/ps5repo_cache/refresh.txt`). If so,
the UI first fetches the stamp file with the build date. The extension
(`indexRefreshStamp`) compares it with the list it has and, when that is
current, notes the check and shows a message. Only otherwise does the UI
download `index/repo-index.json` and send it to the extension in 32 KB pieces
(`indexRefreshStart`, `indexChunk`, `indexRefreshEnd`); the extension
stores it in `<user>/ps5repo_cache/index.json` (`/ps5repo/` is the mounted mod
zip itself). A list counts as newer when its build date is later, or the same
date with more mods. The result is shown as a message.

### Index format

```json
{ "built": "2026-12-31", "source": "...", "mods": [
  { "i": "MHWCXRY7O", "r": 37306, "t": "Skeleton Coast", "a": "Murokmakto", "c": 9,
    "d": 164077, "g": 5, "p": "", "v": "1.31", "s": "755 MB", "l": 1773030000,
    "m": "Very large desert map ...", "h": 98778, "ver": "74519", "f": "skeleton_coast_1_31.zip" } ] }
```

`i` repository id, `r` forum resource id, `t` title, `a` author, `c` category
id, `d` downloads, `g` rating, `p` prefix (Beta, Outdated, ...), `v` version
string, `s` size text, `l` last update (unix time), `m` description, `h`
discussion thread id, `ver` repository version, `f` file name.

## 6. Development bridge

`src/ps5dev` runs Lua on the console from a file: a command dropped at
`<user>/ps5dev/cmd.lua` is executed within about a second and its result is
written to `<user>/ps5dev/out/<name>.txt`. UI JavaScript runs with
`be:executeJS(...)` and reports back with `window.beamng.sendEngineLua(...)`.
See `dev/README.md`. Remove `ps5dev.zip` when it is not needed: anything that
can write that file runs code in the game.

## 7. Other notes

- Overwriting a file on `/data` is seen by the game within about a second.
  Creating a new file can take about 90 seconds to show up.
- Text files for the game must be UTF-8 without BOM. PowerShell
  `Set-Content -Encoding UTF8` writes a BOM, which breaks the game's JSON.
- Zip entries must use forward slashes. PowerShell's `Compress-Archive` writes
  backslashes and the game cannot read those zips. `tools/build-mods.ps1` packs
  with .NET `ZipArchive`.
- New mods dropped into the mods folder are active by default in this build.
  Lua extensions in a new zip load on the next game start.

## Freeroam terrain compatibility

The repository extension stays loaded across mission changes. Before the engine
reads scene objects, ps5terrain checks mounted ZIP maps for TerrainBlock entries
without a texture set and legacy TerrainMaterial definitions in materials.cs
or materials.json. It creates a temporary ZIP with replacement definitions and
scene references, then unmounts it after startup. Ground model names are retained.
The built-in Italy and Snowy Mountain palettes approximate the original textures.

Tested on a PS5 Pro running 13.60 with Car Jump Arena and the Kingsway.
Modern terrain, loose files and older single-file missions are outside this
conversion. Other causes of loading failures may still affect individual mods.

In 1.0.5 the loader also matches a scene's terrainFile to the datafile in
a .terrain.json descriptor. It fills missing layer names with stock materials
and preserves any definitions already collected. The warning_material
placeholder uses the DIRT ground model. The layer is removed after loading.
