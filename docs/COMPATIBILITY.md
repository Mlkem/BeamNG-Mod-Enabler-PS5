# Compatibility and recovery for 1.1.0

The game target is PPSA30451, version 01.041.002. Firmware alone cannot establish compatibility. Other title IDs and game updates may use different UI files or settings.

| Setup | Evidence |
|---|---|
| 13.60, PS5 Pro, ShadowMount+ | Direct installation, game startup, profile timings and safe mode recovery tested. The 1.1.0 release candidate installed and verified existing EarthNG files. |
| 14.42, Kraken Mount 0.6.3, OnionHEN 1.1.0, PS5Upload | Earlier manual build worked for one tester. The installer page failed to open. A crash was reported during cache rebuilding. The cause is unknown. |
| Other 13.x and 14.x, earlier and later firmware | No verified result. |
| etaHEN, other mount managers, other versions or base PS5 | No verified result for this build. |

## Before updating

Close the game and finish transfers in PS5Upload or FTP. Use one installer at a time. Avoid overlapping copies of the same overlay. If files already differ, check whether another mod customized them. The installer replaces those files and keeps the old copies. Manual copying requires your own backup.

- **Blank page** — Check /data/beamng-mod-enabler/install.log for the browser result and selected local port (8095–8097). If the page never opens, use the manual archive. A browser failure alone says nothing about game compatibility.
- **Missing Mods tab** — Check that the correct game version and overlay are active and the manager has finished refreshing. The installer checks files on disk only. It cannot tell when Kraken Mount or ShadowMount+ finishes rebuilding. Wait before opening BeamNG.
- **Interrupted install** — Keep the game closed. Check install.log and the matching upgrade folder in /data/beamng-mod-enabler. Retry with the same version to complete a partial installation. To recover custom files, follow the log mapping for each .old file. Keep the backups until verified. Power loss can interrupt rollback.
- **Crash during Freeroam** — Use Original, pause repository mods and try a stock map and car. Then test the added map and car separately. Include exact versions, cache state, map and vehicle in a report. A session record shows the last completed step, not the cause of a crash.
- **Removing the mod** — Reset all choices, start the game once, wait at the main menu and close it. If restore remains pending, keep the backup files and check the game log for ps5options. Manual users can set ps5-options.txt in the game user folder to sixteen zeros before that launch.

The installer does not change system software or manager settings. Reports use the software names you select. No environment is auto-detected from firmware.

[Kraken Mount](https://github.com/quer3q/kraken-mount) · [etaHEN](https://github.com/etaHEN/etaHEN)
