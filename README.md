# BeamNG Mod Enabler for PS5

[Download the 1.0.7 installer](https://github.com/Mlkem/BeamNG-Mod-Enabler-PS5/releases/download/v1.0.7/BeamNGModEnabler.elf) · [Release notes](https://github.com/Mlkem/BeamNG-Mod-Enabler-PS5/releases/tag/v1.0.7)

Adds addon/mod support to BeamNG.drive on a jailbroken PS5 and makes the
in-game Repository screen work without a PSN or BeamNG account: browse the
BeamNG mod repository, install, update and remove mods as on PC.

[![Support Mlkem on Ko-fi](https://img.shields.io/badge/Support%20Mlkem-Ko--fi-FF5E5B?logo=kofi&logoColor=white)](https://ko-fi.com/mlkem)

Tested on:

- PS5 CFI-7119B (digital edition), system software 13.60
- BeamNG.drive title `PPSA30451`, version `01.041.002`
- ShadowMount+ (backport overlay) and Payload Manager payloads

**Community report on firmware 14.42** — [u/False_Cabinet_1475](https://www.reddit.com/user/False_Cabinet_1475/) using Kraken Mount 0.6.3
and the same game version confirmed that manual installation worked with an
earlier build. They opened Mods, loaded the local catalog and installed a
repository download. The installer page did not open on their setup.
Search, map compatibility and this build after a fresh boot remain unverified
on 14.42. This report does not establish support for every 14.x version.

Thanks to **u/False_Cabinet_1475** for the 14.42 testing and diagnostic
report, the Category and Date dropdown fix, and the Kraken Mount cache warning.

Not affiliated with BeamNG GmbH. Use at your own risk.

## What's new in 1.0.7

Optional graphics presets, a frame meter, safe mode, terrain options, local diagnostics and a QR code for drafting GitHub issues. The installer checks replacements and backs up changed files.

[Benchmark results](docs/v1.0.7.md) · [Compatibility and recovery](docs/COMPATIBILITY.md)

To upgrade, close BeamNG.drive, run the new installer and choose **Update**.
If the installer shows **Repair**, use it to restore missing files. Start
the game after the mount cache finishes rebuilding. Your saves and downloaded mods stay in place.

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

## Install

BeamNG.drive must be installed. Back up your game data and saves first.
The 1.0.7 game files were tested on 13.60. The new ELF still needs a console test.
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
3. Start the game: Main menu > Mods > Repository.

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

MIT, see `LICENSE`. Files under `overlay/` are derived from BeamNG.drive game
files and belong to their original copyright holders.
