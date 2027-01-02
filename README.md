<h1 align="center"><img src="docs/road.svg" alt="BeamNG Mod Enabler for PS5" width="100%"></h1>

<p align="center"><strong>Find and install vehicles, maps and parts from the in-game Mods menu.</strong><br>
Browse more than 11,000 mods with your controller. No PSN or BeamNG account required.</p>

<p align="center">
  <a href="https://github.com/Mlkem/BeamNG-Mod-Enabler-PS5/releases/latest/download/BeamNGModEnabler.elf"><img src="docs/installer.svg" width="208" alt="Download installer ELF"></a>
  &nbsp;
  <a href="https://github.com/Mlkem/BeamNG-Mod-Enabler-PS5/releases/latest/download/BeamNGModEnabler-manual.zip"><img src="docs/manual.svg" width="208" alt="Download manual ZIP"></a>
</p>

<p align="center">
  <a href="https://github.com/Mlkem/BeamNG-Mod-Enabler-PS5/releases/latest"><img alt="Latest version" src="https://img.shields.io/github/v/release/Mlkem/BeamNG-Mod-Enabler-PS5?label=release&amp;color=ef7628"></a>
  <a href="https://github.com/Mlkem/BeamNG-Mod-Enabler-PS5/releases"><img alt="Release downloads" src="https://img.shields.io/github/downloads/Mlkem/BeamNG-Mod-Enabler-PS5/total?color=3278bb"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-267963"></a>
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#by-copying-files">Manual setup</a> · <a href="#compatibility">Compatibility</a> · <a href="docs/v1.0.7.md">Benchmarks</a> · <a href="https://github.com/Mlkem/BeamNG-Mod-Enabler-PS5/issues/new">Report a problem</a>
</p>

<p align="center">
  <a href="https://ko-fi.com/mlkem"><img src="docs/support.svg" width="386" alt="Support Mlkem on Ko-fi"></a><br>
  If you’re enjoying the mod, buying me a coffee helps me keep testing maps and working on updates. Thanks!
</p>

> [!IMPORTANT]
> Requires a jailbroken PS5 and BeamNG.drive **PPSA30451 · 01.041.002**. Close the game before updating. Wait for any mount cache rebuild to finish before launching.

## EarthNG in 1.1.0

**[EarthNG](https://earthng.com/) © 2026 [Alezx311](https://github.com/Alezx311)**

Alezx311 created EarthNG. The PS5 installer and DualSense controls are an independent community integration. The installer downloads EarthNG and map packs directly from their official sources.

[Source code](https://github.com/Alezx311/earthng) · [Official releases](https://github.com/Alezx311/earthng/releases) · [MIT licence for the code](https://github.com/Alezx311/earthng/blob/master/LICENSE)

Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). Map data and third-party artwork retain their own licences. See the [third-party notices](https://github.com/Alezx311/earthng/blob/master/THIRD_PARTY_NOTICES.md) and the credits included in each pack.

Close BeamNG, install the enabler and open **EarthNG** in the installer. Choose **Check official downloads** to fetch the latest stable [EarthNG release](https://github.com/Alezx311/earthng/releases/latest) by Alezx311. EarthNG is optional. No maps or EarthNG binaries are bundled in the ELF.

Install **Planet**, then filter the [catalogue](https://dl.earthng.com/index.json) for a region such as Nova Scotia and download it. Keep the page open until verification finishes. The installer checks sizes and SHA-256 hashes and keeps replaced files under `/data/beamng-mod-enabler`. Allow room for both copies. Individual packs over 8 GiB are hidden.

Open **Freeroam → EarthNG - Planet**. Use the D-pad to highlight an installed region and press Cross to open it. L1 and R1 switch packs. Press Square and enter a place name or coordinates such as `44.646175, -63.572522`. Names come from the selected pack. Coordinates need installed coverage. Confirm your destination with Cross, then finish vehicle selection and start Freeroam.

| DualSense | Action |
| --- | --- |
| D-pad up / down | Highlight a result |
| D-pad left / right | Switch between places, favourites, recent destinations and settings |
| Cross | Open a pack or select and confirm a place |
| Circle | Cancel, clear the search or go back |
| Triangle | Save or remove a favourite |
| Left / right stick | Move the pin / pan the map in the loaded level |
| L2 / R2 | Zoom out / in on the loaded map |
| Options | Change cursor speed, scenery or startup location |
| Touchpad | Open or close the picker while driving |

The controller adapter targets EarthNG 1.5.0. A newer upstream build can change the menu code and prevent controller support from loading. The original Planet ZIP stays intact.

## Graphics and troubleshooting

| Option | What it does |
|---|---|
| 🏎️ **Graphics** | Pick a preset or tune frame limits, upscaling, shadows and reflections. Original keeps your game settings. |
| 📊 **Performance** | Show frame times while driving. [Compare all seven presets](docs/v1.0.7.md) from the PS5 Pro test. |
| 🛠️ **Recovery** | Pause downloaded repository mods in safe mode, then restore them when you’re done testing. |
| 📋 **Diagnostics** | Save the last map, vehicle and loading step locally. Scan a QR code to review a GitHub issue before posting. |

## Compatibility

| Console and software | What we know |
|---|---|
| PS5 Pro CFI-7119B · 13.60 · ShadowMount+ | Tested installation, EarthNG file verification and driving on the Pro. |
| 14.42 · Kraken Mount 0.6.3 | A tester installed an earlier build manually and downloaded a mod. The installer page didn’t open. |
| Other firmware and software combinations | Unverified. [Check the compatibility and recovery guide](docs/COMPATIBILITY.md). |

Thanks to [u/False_Cabinet_1475](https://www.reddit.com/user/False_Cabinet_1475/) for the 14.42 diagnostics, the Category and Date dropdown fix, and the Kraken Mount cache warning.

## Install

BeamNG.drive must be installed. Back up your game data and saves first.
The installer uses a game overlay and a writable user folder. ShadowMount+ was used on the Pro. A kstuff-only setup has not been verified.
For the reported 14.42 setup, see [By copying files](#by-copying-files).

### With the installer ELF

1. Close BeamNG.drive. Get `BeamNGModEnabler.elf` from the [Releases](../../releases) page (same
   file as `installer/BeamNGModEnabler.elf`) and send it to a payload loader;
   run it (from USB through Payload Manager, or from a PC with elfldr or
   PS5Upload).
2. The PS5 browser opens the installer page. It shows what is installed and
   what will be added. Press **Install** (later runs show **Update** or
   **Repair** when the files differ). Close the page with Circle when done;
   the installer closes by itself when the page is not open anymore.
3. Wait for the mount cache to finish rebuilding. Start the game and open **Main menu → Mods → Repository**.

If the browser does not open, reboot the console and run the ELF again. What
the installer did is in `/data/beamng-mod-enabler/install.log`.

### Uninstall

Reset all installer options and start BeamNG once to restore saved graphics and paused mods. Close the game.

Run the ELF again and press **Uninstall** twice (the second press confirms).
This removes matching installed files and keeps changed copies. It keeps settings, saves and
downloaded mods in `/data/beamng/user`.

### By copying files

> **Kraken Mount users** — Close the game before changing any files.
> Wait for the current cache rebuild to finish (`cache built in … s`)
> before starting BeamNG.drive. A tester reported a game termination and
> subsequent Safe Mode recovery after launching during a rebuild. The cause
> of the recovery has not been independently established.

1. Copy `overlay/` to `/data/homebrew/backports/PPSA30451/`, keeping the paths:

   ```
   /data/homebrew/backports/PPSA30451/game/startup.ini
   /data/homebrew/backports/PPSA30451/game/ui/entrypoints/main/main.css
   /data/homebrew/backports/PPSA30451/game/ui/modules/modmanager/modmanager.js
   /data/homebrew/backports/PPSA30451/game/ui/ui-vue/dist/rt-modules.js
   ```

2. Copy `prebuilt/ps5repo.zip` to `/data/beamng/user/current/mods/` (create
   the folder if needed).
3. Wait for any mount cache rebuild to finish, then open Main menu → Mods → Repository.

`tools/deploy.ps1` does this over FTP. It has not been tested on other
setups; see the comments in the script.

For manual removal, close the game and remove only the four overlay files
listed above and `/data/beamng/user/current/mods/ps5repo.zip`. Keep the
user folder and any other overlay files.

## Searching and filtering mods

Highlight the search field on the Mods or Repository tab and
press **Cross (✕)** to open the PS5 keyboard. Confirm to apply the search or cancel
to keep the previous text. Confirm an empty field to clear the filter.

In Repository, open **Categories** and use the D-pad and **Cross** to toggle
each category. For example, selecting Air and Boats shows both groups.
Deselect the last category to return to **All**. Press **Circle** to close the
picker and keep your selections.

## What works

- Mods in `<user>/mods/*.zip` are mounted (verified with a test vehicle)
- Mods entry in the main menu
- Visible controller focus on Mods and Repository. Moving along the tab bar switches tabs.
- Repository tab: list, search, category filter, sort, icons, details page
- Install from BeamNG's CDN without login (tested with a 77 MB mod)
- Check for updates (update download tested)
- Mod list: the full repository list (11,005 mods at release) ships with the mod.
  When the Repository tab is opened, the game checks once a day (console
  online) whether a newer list exists and downloads it only then
- Detail page buttons reachable with the controller (stock focus ring)
- Installer ELF (`installer/BeamNGModEnabler.elf`) with a web page for install
  and uninstall

## How it works

Nothing in the installed game is modified. Files are added in two places:

1. `/data/homebrew/backports/PPSA30451/` (ShadowMount+ backport overlay)
   - `game/startup.ini`: sets the user folder to `/data/beamng/user`, which is
     writable, so the mod manager can work like on PC
   - `game/ui/ui-vue/dist/rt-modules.js`: shows the Mods button in the menu
   - `game/ui/entrypoints/main/main.css`, `game/ui/modules/modmanager/modmanager.js`:
     controller focus, tab switching, search keyboard, picker cleanup and mod list refresh
2. `/data/beamng/user/current/mods/ps5repo.zip`
   - a mod that answers the game's repository requests from a local index and
     downloads the original zips from BeamNG's download endpoint, which needs
     no login

See [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) for details.

## Mod list (index)

The mod ships with the full list (`index/repo-index.json`). The list is rebuilt
weekly by GitHub Actions and published with a small stamp file that holds the
build date. When you open the Repository tab, the game checks once a day
(console online) that stamp and downloads the new list only if it is newer than
the one on the console. A message shows the result. If the console is offline,
the list already on the console is used.

To build the index yourself (Node.js 20+, PowerShell for the zip):

```powershell
node tools\build-repo-index.mjs           # reads the public mod pages, takes about 40 minutes
.\tools\build-mods.ps1                    # packs the mod with the new index
```

Copy `prebuilt\ps5repo.zip` to the console and restart the game. Re-runs only
read pages that are not cached in `index\.cache`.

### Building the installer

The installer must be built with clang 18 and lld 18 (the firmware 14.x
loaders do not start payloads built with newer versions). Clone
[ps5-payload-dev/sdk](https://github.com/ps5-payload-dev/sdk) and run:

```powershell
.\tools\build-sdk.ps1 -Src <sdk clone> -Llvm <LLVM 18 bin folder>   # startup code, libc, firmware stubs
.\tools\patch-ui.ps1 -ExtractDir <extracted game folder> -OverlayDir <repo>\overlay   # rebuilds overlay\
.\tools\build-mods.ps1                                               # rebuilds prebuilt\
.\tools\build-installer.ps1 -Sdk <target folder from build-sdk.ps1> -Llvm <LLVM 18 bin folder>
```

## Repository layout

| Path | Content |
| --- | --- |
| `overlay/` | files added next to the game |
| `src/ps5repo/` | repository mod (Lua + index) |
| `src/ps5dev/` | dev bridge: run Lua from a file, see `dev/README.md` |
| `src/ps5testcrate/` | test vehicle |
| `prebuilt/` | built mod zips |
| `installer/` | installer payload: `main.c`, web page in `ui/`, built `BeamNGModEnabler.elf` |
| `index/repo-index.json` | published mod list |
| `index/repo-index.json.stamp` | build date of the published list |
| `tools/patch-ui.ps1` | builds `overlay/` from an extracted game dump |
| `tools/build-repo-index.mjs` | builds the mod list |
| `tools/build-mods.ps1` | packs `src/` into mod zips |
| `tools/build-sdk.ps1` | builds the SDK parts a payload links against, with clang 18 |
| `tools/build-installer.ps1` | builds the installer ELF from `overlay/` and `prebuilt/` |
| `tools/deploy.ps1` | uploads overlay and mods over FTP |
| `dev/tests/repository.lua` | offline checks for ranking, filters and pagination |
| `docs/HOW-IT-WORKS.md` | technical notes |

## Licence

Independent community project. Not affiliated with BeamNG GmbH. Use at your own risk.

MIT, see `LICENSE`. Files under `overlay/` are derived from BeamNG.drive game
files and belong to their original copyright holders.
