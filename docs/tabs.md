# Tabs

[README](../README.md) · **English** · [简体中文](zh-CN/tabs.md)

The addon edits `/data/misc/keystore/omk/config.toml` (trust, device identity) and `/data/misc/keystore/omk/injector.toml` (scoop target list, filter, intercept). Comments and keys the UI does not know about are kept. Every save makes a timestamped backup in `/data/adb/omk_control/backup`.

| Tab | What it does |
| --- | --- |
| Main (first) | OMK status card, **Play Integrity provider** card (which of PIF Inject / Play Integrity Fix / Play Integrity Fork is installed and switched on, whether a restart is still needed, Zygisk), **WebUI on the Oh My Keymint card**, recommended modules, then Keymint `log_level` (dropdown), `retire_stale_keybox_bound_keys`, `force_skip_system_biometric_hat_verification` |
| Keybox (second) | Imports that replace the TEE keybox (first), the keybox in use, a collapsed TEE library, and a separate StrongBox section with its own library and import, see [Keybox](keybox.md) |
| Play Integrity (third) | Not built yet: a greyed-out preview behind a big "Coming soon" of what is planned (the options of PIF Inject and Play Integrity Fork: fingerprint, spoofBuild / spoofProps / spoofProvider / spoofSignature / spoofVendingFinger / spoofVendingSdk, logs). Only the top line works: the built-in switch is off and cannot be changed, and it says which installed provider is doing the job, for example "Disabled, using PIF Inject (KOWX712) instead". |
| Targets | Edit the `scoop` list with an installed-app list (search, show system apps, sort by selected / name / install time / last used, **Select all**, **Deselect unnecessary** for root tools and Xposed modules, **Refresh list**) or by package name. Each app shows its icon and its name with the package name under it (both taken from the module manager; search matches the name or the package, and if your manager cannot provide names or icons the package name and a letter are shown instead). After saving, **Close changed apps (n)** closes the apps you switched on or off, so they start again with the new setting: Oh My Keymint's [configuration guide](https://github.com/qwq233/OhMyKeymint/blob/master/docs/CONFIGURATION.md) asks to close and reopen affected apps after changing app routing. For Play services only its DroidGuard process (`com.google.android.gms.unstable`) is closed; root managers and core Android processes are never closed. A switch at the top, on by default, adds newly installed apps automatically (see [Notes](notes.md)) |
| Trust | Pickers (Auto / Latest / Random / Custom) with a small "Default" line for `os_version`, `security_patch`, the OS / vendor / boot patch levels, `vb_key`, `vb_hash`, plus `verified_boot_state` and `device_locked` |
| Device | `[device]` identity. Leave a field empty to use the system property shown as "Default". OMK requires these keys, so the property value is written to the file. OMK itself fills them with the system values when it creates `config.toml`; a value equal to the system one (including the partition copies such as `ro.product.vendor.*`, and the real manufacturer saved by RKP-Mfr-Auto-Match, which changes `ro.product.manufacturer`) is shown as empty (Default) and kept as it is when you save. Type a value to override it |
| Filter | injector `[main]` (the injector's own log level, separate from the keymint one in Main), `[filter]`, `[intercept]` |
| Raw | Edit either file as text |
| Tools | Restart keymint / injector. **Backups**: every save, restore or keybox change keeps the old file (the new-app monitor too); the newest 20 of each file are kept in `/data/adb/omk_control/backup`. Each backup shows which file it is, when, and its size; **Restore** (tap twice) puts it back and backs up the current file first, so a restore can be undone. The file keeps its owner, permissions and SELinux label |
| Settings | Language (System, English, 简体中文), color theme (System, Light, Dark, AMOLED), **Updates** (channel Release / Pre-release / Canary (CI), check for updates, update; see [Notes](notes.md)), **Debug log** (see [Notes](notes.md)), links |

The two log levels are different settings (`config.toml [main]` for the keymint daemon, `injector.toml [main]` for the injector), so both are kept.

`root_kek_seed` and `kak_seed` are deliberately not exposed in the forms.
