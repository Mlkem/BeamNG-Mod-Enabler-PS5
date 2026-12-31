# How it works

Technical notes from bringing addons and the official mod repository to
BeamNG.drive on a jailbroken PS5 (title `PPSA30451`, version `01.041.002`,
game build `0.41.0.0`). Everything here was verified on the console unless marked
otherwise.

## 1. Deployment: a backport overlay, no repacking

The game package is ~15.6 GB. Repacking it for every change is impractical, so
nothing in the installed game is modified. ShadowMount+ supports *backport
overlays*: a file placed at

```
/data/homebrew/backports/PPSA30451/<relative path inside the game>
```

is used instead of the original inside the game's sandbox. This project ships
such a tree in `overlay/game/`.

Files overlaid:

| File | Change |
| --- | --- |
| `game/startup.ini` | `UserPath = /data/beamng/user` |
| `game/ui/ui-vue/dist/rt-modules.js` | main-menu "Mods" button visible in console (simple-menu) mode |
| `game/ui/entrypoints/main/main.css` | controller focus ring for clipping Material elements |
| `game/ui/modules/modmanager/modmanager.js` | focus ring applied inline; tab bar follows controller focus |

## 2. A writable user folder

The console build keeps its user folder on a read-only mount. `startup.ini`
accepts a `UserPath`, and ShadowMount+ exposes the homebrew data partition as
`/data` inside the game's sandbox. Pointing the user path at
`/data/beamng/user` gives the game a normal writable profile:
`/data/beamng/user/current/{settings,mods,screenshots,...}`.

With that in place the stock mod manager behaves exactly like on PC: it scans
`<user>/mods/*.zip`, mounts them, and the usual activate/deactivate/unpack
functions work. A tiny test vehicle (`src/ps5testcrate`) was spawned in-game this
way with no errors, which proved the pipeline before anything else was built.

## 3. Showing the mods menu

The console build is in "simple menu" mode. In the compiled Vue bundle
(`rt-modules.js`) the main-menu buttons are gated:

```js
($setup.repoEnabled && !$setup.isSimpleMenu)      // "Repository" variant
(!$setup.isSimpleMenu)                            // "Mods" variant, right after it
```

`tools/patch-ui.ps1` replaces the first with `(false)` (the repository needs
login, which we cannot provide on the console) and the second with `(true)`.
Each pattern must occur exactly twice in the file; the script aborts otherwise
so a game update cannot silently produce a broken bundle.

## 4. Controller navigation in the Mods screens

The mods screens are the older AngularJS / Angular Material UI. Controller
input is handled by the newer Vue UI's navigation service (`window.bridge.uiNavService`
→ "crossfire"), which moves DOM focus between elements matching
`[bng-nav-item], [ng-click], [href], ...` and adds a `focus-visible` class.

Observations on the console:

- Movement itself is correct: tiles ↔ tab bar ↔ rows all resolve in every direction.
- The stock focus indicator is `.focus-visible::before` in `main.css`: a 3 px
  orange border placed 5 px **outside** the element. `md-tab-item`, `md-grid-tile`,
  `md-list-item` and `md-card` have `overflow: hidden`, so the border is clipped
  away entirely — measured: focused tab `outline: none`, no shadow, no background
  change.
- Tabs only switch on click.

Fix (`main.css` + appended block in `modmanager.js`): draw the ring *inside* the
element (`outline: 3px solid #f60; outline-offset: -3px`), apply it inline on
controller focus and clear it on blur, and switch to a tab when it receives
controller focus. Mouse behaviour is unchanged.

## 5. The repository without a login

### What the game does normally

The repository screen (`ui/modules/repository`) asks the Lua side:

| UI action | Lua (`core/repository.lua`) | Server |
| --- | --- | --- |
| list / search / filter / sort / page | `requestMods` | `POST s1/v4/getMods` |
| details | `requestMod` | `GET s1/v4/getMod/<tagid>` |
| subscribe (the `+` / Subscribe button) | `modSubscribe` → download | `POST s2/v4/modSubscribe/<tagid>` |
| unsubscribe | `modUnsubscribe` | `POST s2/v4/modUnsubscribe/<tagid>` |
| check for updates | `core_modmanager.checkUpdate` | `POST s2/v4/modSync` |

`core_online.downloadURL` refuses to download when `Engine.Online.isAuthenticated()`
is false, which it always is on the console.

### Findings about the services

- `s1/v4/getMods` and `s1/v4/getMod/<id>` answer `403` without an account token.
  The token is obtained through the platform store login (Steam / PSN / Xbox).
  On the PS5 the game cannot sign in to PSN at all:
  `PlayStation5OnlineServiceProvider: Failed to authenticate: -0x7fbefec3`.
  This is not fixable from inside the game.
- `s2/v4/*` (account endpoints) answer `404` without a token.
- The **download endpoint works without login**:
  `GET s1/v4/download/mods/<tagid>/<version>/<filename>` → `302` to a signed
  Cloudflare R2 URL, which the game's HTTP client follows. The zip is the
  unmodified original and contains `mod_info/<ID>/info.json`, so the mod manager
  recognises it by its repository id as usual (verified: a downloaded mod shows
  title, version, id and is active).
- `.../<tagid>/<version>/icon.jpg` is served by the same endpoint and is used by
  the UI for the icons; the in-game UI loader fetches it from
  `https://api.beamng.com` directly (verified: icons render).
- The game's HTTP client (`SecureComm.apiCall`) always prefixes the uri with
  `https://api.beamng.com/`; it has no option for a different base URL, a
  User-Agent or redirect handling.
- There are no CORS headers anywhere on BeamNG's side, so UI JavaScript can only
  reach the API itself; the forum and CDN are not readable from the UI.
- The forum's resource pages on `www.beamng.com/resources/` are public. The
  "Unique ID" shown there (`M6HC5J9SV`) is the in-game `tagid`, the
  `download?version=<id>` link carries the repository version, and following it
  (a browser User-Agent is required) reveals the **file name**, which the author
  chooses and which cannot be derived from anything else. Old versions are purged
  from the CDN, so only the current version can be resolved.
- The forum's resource categories use the same ids as the game's category list
  (3 Land, 8 Scenarios, 9 Terrains/Levels/Maps, 12 Skins, ...).
- The forum temporarily blocks an address that fetches a few hundred pages in a
  short time (TCP connect timeout on 443 for roughly an hour). The index builder
  throttles itself to one request per 400 ms and caches results.

### The `ps5repo` mod

`src/ps5repo` is a normal BeamNG mod zip containing:

- `lua/ge/extensions/ps5repo.lua` — the bridge
- `ps5repo/index.json` — the index built by `tools/build-repo-index.mjs`

On load the extension replaces the repository functions on
`extensions.core_repository` with index lookups and `core_modmanager.checkUpdate`
with an index comparison, and sets `Engine.Online.isAuthenticated` to return
`true` (a plain Lua table, only read by Lua) so the download function works.

| Function | Behaviour |
| --- | --- |
| `requestMods(query, order_by, order, page, categories)` | filters/sorts the index, 12 per page, emits `ModListReceived` with the same fields as the server |
| `requestMyMods` | same, restricted to installed mods |
| `requestMod(tagid)` | emits `ModReceived` with the details record |
| `modSubscribe(tagid)` | queues the download of `<tagid>/<version>/<filename>` from the official endpoint; progress via `downloadStatesChanged`, result via `ModDownloaded` |
| `modUnsubscribe(tagid)` | removes the mod |
| `checkUpdate()` | compares index versions with the installed `resource_version_id` and queues newer ones |

Downloads go through the stock `core_online.apiCall` with the stock progress
events, so the UI shows the usual progress indicators. Auto-mounting is disabled
while downloading and re-enabled afterwards, as the stock code does.

### Index format

```json
{ "built": "2026-12-31", "source": "...", "mods": [
  { "i": "MHWCXRY7O", "r": 37306, "t": "Skeleton Coast", "a": "Murokmakto", "c": 9,
    "d": 164077, "g": 5, "p": "", "v": "1.31", "s": "755 MB", "l": 1773030000,
    "m": "Very large desert map ...", "h": 98778, "ver": "74519", "f": "skeleton_coast_1_31.zip" } ] }
```

`i` repository id, `r` forum resource id, `t` title, `a` author, `c` category id,
`d` downloads, `g` rating, `p` prefix ("Beta", "Outdated", ...), `v` version
string, `s` size text, `l` last update (unix time), `m` description, `h`
discussion thread id, `ver` repository version, `f` file name.

## 6. Development bridge

`src/ps5dev` (`prebuilt/ps5dev.zip`) runs Lua on the console from a file: a
command dropped at `<user>/ps5dev/cmd.lua` is executed within about a second and
its result written to `<user>/ps5dev/out/<name>.txt`. On the console's data
partition this is `/data/beamng/user/current/ps5dev/`. UI JavaScript can be
executed from Lua with `be:executeJS(...)` and can report back with
`window.beamng.sendEngineLua(...)`. See [dev/README.md](../dev/README.md).

Note: this is remote code execution by file. Remove `ps5dev.zip` when it is not
needed.

## 7. Other observations

- Overwriting an existing file on `/data` is seen by the game within about a
  second; the first creation of a *new* file can take about 90 seconds to show up.
- Text files for the game must be UTF-8 **without BOM** (PowerShell
  `Set-Content -Encoding UTF8` writes a BOM, which breaks the game's JSON).
- Zip entries must use forward slashes; PowerShell's `Compress-Archive` writes
  backslashes and the game cannot read those zips. `tools/build-mods.ps1` packs
  with .NET `ZipArchive` instead.
- New mods dropped into the mods folder are registered and **active** by default
  in this build; Lua extensions inside a new zip load on the next game start.
