# OMK Control

A small KernelSU WebUI addon for [Oh My Keymint](https://github.com/qwq233) (OMK). It is a separate module and only reads and writes OMK's own config files:

- `/data/misc/keystore/omk/config.toml` (trust, device identity)
- `/data/misc/keystore/omk/injector.toml` (scoop target list, filter, intercept)

Comments and any keys the UI does not know about are preserved. Every save makes a timestamped backup in `/data/adb/omk_control/backup`.

## Tabs

| Tab | What it does |
| --- | --- |
| Targets | Edit the `scoop` list (add by name, quick presets, pick from installed apps) |
| Trust | `security_patch`, `vb_key`, `vb_hash`, `verified_boot_state`, `device_locked`, `os_version` |
| Device | `[device]` identity values |
| Filter | injector `[main]`, `[filter]`, `[intercept]` |
| Keybox | Install keybox XML to paths you choose per slot (default and StrongBox) |
| Raw | Edit either file as text |
| Tools | Restart keymint / injector, restore backups |

## Install

1. `./build.sh` creates `omk-control-<version>.zip`.
2. Flash the zip in KernelSU (or Magisk with a WebUI host such as WebUI X). It installs hot: the WebUI works right away, no reboot.
3. Open the module's WebUI from the module list.

## Notes

- The keybox tab does not assume where OMK reads its keyboxes. You set the destination path per slot yourself, based on OMK's own docs for your version. Keybox content is never displayed back.
- `root_kek_seed` and `kak_seed` are deliberately not exposed in the forms.
- Restart keymint/injector uses OMK's documented `persist.sys.omk.restart.*` properties, with the `/data/adb/omk/restart.*` marker files as fallback.
- Run the helper tests with `node tests/toml.test.js`.

Early version, test on a spare setup first.

## Reboots

Nothing in this module needs a reboot to install or to use. Config changes apply with the restart buttons. The only case that needs a reboot is switching `vb_key` or `vb_hash` away from `random`; the UI shows a Reboot banner after saving that.
