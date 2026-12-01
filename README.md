# OhMyKeymint-webui-addon

**English** | [简体中文](README.zh-CN.md) | [Bahasa Indonesia](README.id.md)

A small KernelSU WebUI addon for [Oh My Keymint](https://github.com/qwq233/OhMyKeymint) (OMK). It is a separate module and only reads and writes OMK's own config files:

- `/data/misc/keystore/omk/config.toml` (trust, device identity)
- `/data/misc/keystore/omk/injector.toml` (scoop target list, filter, intercept)

Comments and any keys the UI does not know about are preserved. Every save makes a timestamped backup in `/data/adb/omk_control/backup`.

## Tabs

| Tab | What it does |
| --- | --- |
| Targets | Edit the `scoop` list with an installed-app list (search, show system apps, sort by selected / name / install time / last used, **Select all**, **Deselect unnecessary** for root tools and Xposed modules, **Refresh list**) or by package name |
| Main | Keymint `log_level` (dropdown), `retire_stale_keybox_bound_keys`, `force_skip_system_biometric_hat_verification` |
| Trust | TEESimulator-style pickers (Auto / Latest / Random / Custom) with a small "Default" line for `os_version`, `security_patch`, the OS / vendor / boot patch levels, `vb_key`, `vb_hash`, plus `verified_boot_state` and `device_locked` |
| Device | `[device]` identity. Leave a field empty to use the system property shown as "Default" (OMK requires these keys, so the value is written to the file) |
| Filter | injector `[main]` (the injector's own log level, separate from the keymint one in Main), `[filter]`, `[intercept]` |
| Keybox | Apply a keybox to TEE, StrongBox or both from a source: AOSP, the public keybox repository (KOWX712), custom https sources, a local file, or paste. Remove the StrongBox one so it follows TEE |
| Raw | Edit either file as text |
| Tools | Restart keymint / injector, restore backups |
| Settings | Language (System, English, 简体中文, Bahasa Indonesia), color theme (System, Light, Dark, AMOLED), links |

Keybox sources work like Tricky Addon's. The AOSP key is the public software test key (not a Google hardware chain). Keyboxes from public repositories are shared by others and can be revoked at any time. The app exclude list is adapted from [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List) (Apache-2.0).

## Requirement

The original [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint) module must be installed first. The installer checks it and refuses to install when:

- Oh My Keymint is not installed (or is scheduled for removal).
- A fork is installed (the author or `updateJson` in its `module.prop` is not the original's).
- It cannot be verified as the original (no update link in its `module.prop`).

OMK installed in the same session still counts, even before the reboot: the installer also looks at the manager's pending-update folder. In that case the WebUI is ready right away, but OMK only creates `config.toml` and `injector.toml` on its first start, so saving is disabled until you reboot once. A status line at the top of the WebUI shows what was detected (version, running / starts after reboot, disabled). The check only reads `module.prop`, so a fork that copies the original's author and update link cannot be told apart.

## Install

1. Get a zip from GitHub Actions or a release (see Build and release), or run `./build.sh` locally.
2. Flash the zip in KernelSU (or Magisk with a WebUI host such as WebUI X). It installs hot: the WebUI is available right after the first install, with no reboot, and updates apply live too.
3. Open the module's WebUI from the module list.

## Languages

The WebUI follows the system language by default: English, Chinese (简体中文) or Indonesian (Bahasa Indonesia). Pick one manually under Settings. English is the fallback.

## Notes

- Keybox paths are OMK's own: `/data/misc/keystore/omk/keybox.xml` (TEE) and `/data/misc/keystore/omk/keybox_strongbox.xml` (StrongBox, optional, added upstream in qwq233/OhMyKeymint@24f0c8c "allow to set separate strongbox keybox"). Without the StrongBox file, StrongBox follows the TEE keybox. OMK watches both files and reloads on change.
- Keyboxes are replaced atomically (temp file in the same folder, then one rename) with the old file backed up first. Content is never displayed back. Backups contain private keys, so the backup folder is mode 700.
- With `retire_stale_keybox_bound_keys` on (OMK default), changing the effective keybox deletes keys attested under the old identity, so apps may need to re-register. The Keybox tab shows the current setting.
- `root_kek_seed` and `kak_seed` are deliberately not exposed in the forms.
- Restart keymint/injector uses OMK's documented `persist.sys.omk.restart.*` properties, with the `/data/adb/omk/restart.*` marker files as fallback.
- Run the helper tests with `node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && sh tests/omk_check.test.sh` (CI runs them too).

Early version, test on a spare setup first.

## Reboots

Nothing in this module needs a reboot to install or to use. Config changes apply with the restart buttons. The only case that needs a reboot is switching `vb_key` or `vb_hash` away from `random`; the UI shows a Reboot banner after saving that.

## Hot install

The module has no native libraries, boot scripts or mounts. `customize.sh` swaps the WebUI into `/data/adb/modules/omk_control` through a staging folder (the old WebUI stays if the swap fails), writes `module.prop` last, then clears the manager's pending-update marker. If the live copy fails it says so and asks for a reboot instead. Same approach as RKP-Mfr-Auto-Match.

## Build and release

Layout: the flashable module lives in `module/`, CI scripts in `.github/`.

| Trigger | Result |
| --- | --- |
| Push to `main` or a pull request | Canary build, uploaded as a workflow artifact only |
| Actions > Build & Deploy > Run, mode `pre` | Pre-release `vX.Y.Z-pre.N` with the zip attached |
| Actions > Build & Deploy > Run, mode `release` | Full release, then `update.json` and `changelog.md` are updated on `main` |
| Push a `v*` tag | Pre-release if the tag has a `-`, otherwise a full release |
| Actions > Promote Build | Re-publishes an existing CI artifact or pre-release as `pre` or `release` without rebuilding (has a dry run) |

`versionCode` is time based (`.github/scripts/version_code.sh`), and a build is refused if it would not be higher than the one in `update.json`. Release notes come from commit subjects since the previous tag.

`module.prop` has an `updateJson` link, which only works for devices once the repo is public (raw links of private repos are not reachable). `module.yaml` has no license yet, add the one you want.
