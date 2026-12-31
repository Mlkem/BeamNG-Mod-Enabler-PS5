# BeamNG Mod Enabler for PS5

Adds addon/mod support to BeamNG.drive on a jailbroken PS5 and makes the
in-game Repository screen work without a PSN or BeamNG account: browse the
BeamNG mod repository, install, update and remove mods as on PC.

Tested with title `PPSA30451`, version `01.041.002`.

Not affiliated with BeamNG GmbH. Use at your own risk.

## What works

- Mods in `<user>/mods/*.zip` are mounted (verified with a test vehicle)
- Mods entry in the main menu
- Controller navigation in the Mods and Repository screens (visible focus
  ring, tab bar follows the cursor)
- Repository tab: list, search, category filter, sort, icons, details page
- Install from BeamNG's CDN without login (tested with a 77 MB mod)
- Check for updates (update download tested)
- Mod list refresh from GitHub once a day when the Repository tab is opened
  (needs the console online; the bundled list is used otherwise)
- Detail page buttons reachable with the controller (stock focus ring)

Not done yet:

- Full repository index (the shipped mod contains a 3-mod test index)
- ELF installer

## How it works

Nothing in the installed game is modified. Files are added in two places:

1. `/data/homebrew/backports/PPSA30451/` (ShadowMount+ backport overlay)
   - `game/startup.ini`: sets the user folder to `/data/beamng/user`, which is
     writable, so the mod manager can work like on PC
   - `game/ui/ui-vue/dist/rt-modules.js`: shows the Mods button in the menu
   - `game/ui/entrypoints/main/main.css`, `game/ui/modules/modmanager/modmanager.js`:
     controller focus ring, tab switching, mod list refresh
2. `/data/beamng/user/current/mods/ps5repo.zip`
   - a mod that answers the game's repository requests from a local index and
     downloads the original zips from BeamNG's download endpoint, which needs
     no login

See [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) for details.

## Install

You need a jailbroken PS5 with ShadowMount+ (backport overlays), a way to copy
files to `/data` (FTP payload, PS5Upload, ...) and BeamNG.drive installed.
Back up your game data and saves first.

1. Copy `overlay/` to `/data/homebrew/backports/PPSA30451/`, keeping the paths:

   ```
   /data/homebrew/backports/PPSA30451/game/startup.ini
   /data/homebrew/backports/PPSA30451/game/ui/entrypoints/main/main.css
   /data/homebrew/backports/PPSA30451/game/ui/modules/modmanager/modmanager.js
   /data/homebrew/backports/PPSA30451/game/ui/ui-vue/dist/rt-modules.js
   ```

2. Create `/data/beamng/user` and start the game once. It creates
   `/data/beamng/user/current/`. Quit the game.
3. Copy `prebuilt/ps5repo.zip` to `/data/beamng/user/current/mods/`.
4. Start the game: Main menu, Mods, Repository.

`tools/deploy.ps1` does steps 1 and 3 over FTP. It has not been tested on
other setups; see the comments in the script.

## Mod list (index)

The mod ships with a small test index. The current list is published at
`index/repo-index.json` in this repository. When you open the Repository tab,
the game checks once a day whether that file is newer than the one it has and
downloads it if so. A message shows the result. If the console is offline,
the list already on the console is used.

To build the index yourself (Node.js 20+, PowerShell for the zip):

```powershell
node tools\build-repo-index.mjs           # reads the public mod pages, takes about 40 minutes
copy index\repo-index.json src\ps5repo\ps5repo\index.json
.\tools\build-mods.ps1
```

`prebuilt\ps5repo.zip` then contains the new index. Copy it to the console and
restart the game. Re-runs only read pages that are not cached in
`index\.cache`.

## Repository layout

| Path | Content |
| --- | --- |
| `overlay/` | files added next to the game |
| `src/ps5repo/` | repository mod (Lua + index) |
| `src/ps5dev/` | dev bridge: run Lua from a file, see `dev/README.md` |
| `src/ps5testcrate/` | test vehicle |
| `prebuilt/` | built mod zips |
| `index/repo-index.json` | published mod list |
| `tools/patch-ui.ps1` | builds `overlay/` from an extracted game dump |
| `tools/build-repo-index.mjs` | builds the mod list |
| `tools/build-mods.ps1` | packs `src/` into mod zips |
| `tools/deploy.ps1` | uploads overlay and mods over FTP |
| `docs/HOW-IT-WORKS.md` | technical notes |

## Licence

MIT, see `LICENSE`. Files under `overlay/` are derived from BeamNG.drive game
files and belong to their original copyright holders.
