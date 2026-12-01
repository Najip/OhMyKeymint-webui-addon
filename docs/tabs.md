# Tabs

[README](../README.md) · **English** · [简体中文](zh-CN/tabs.md) · [Bahasa Indonesia](id/tabs.md)

The addon edits `/data/misc/keystore/omk/config.toml` (trust, device identity) and `/data/misc/keystore/omk/injector.toml` (scoop target list, filter, intercept). Comments and keys the UI does not know about are kept. Every save makes a timestamped backup in `/data/adb/omk_control/backup`.

| Tab | What it does |
| --- | --- |
| Main (first) | OMK status card, recommended modules, then Keymint `log_level` (dropdown), `retire_stale_keybox_bound_keys`, `force_skip_system_biometric_hat_verification` |
| Targets | Edit the `scoop` list with an installed-app list (search, show system apps, sort by selected / name / install time / last used, **Select all**, **Deselect unnecessary** for root tools and Xposed modules, **Refresh list**) or by package name. Each app shows its icon (taken from the module manager; a letter is shown if your manager cannot provide icons). A switch at the top, on by default, adds newly installed apps automatically (see [Notes](notes.md)) |
| Trust | Pickers (Auto / Latest / Random / Custom) with a small "Default" line for `os_version`, `security_patch`, the OS / vendor / boot patch levels, `vb_key`, `vb_hash`, plus `verified_boot_state` and `device_locked` |
| Device | `[device]` identity. Leave a field empty to use the system property shown as "Default". OMK requires these keys, so the property value is written to the file. OMK itself fills them with the system values when it creates `config.toml`; a value equal to the system one is shown as empty (Default) |
| Filter | injector `[main]` (the injector's own log level, separate from the keymint one in Main), `[filter]`, `[intercept]` |
| Keybox | Keybox library and apply to TEE / StrongBox, see [Keybox](keybox.md) |
| Raw | Edit either file as text |
| Tools | Restart keymint / injector, restore backups |
| Settings | Language (System, English, 简体中文, Bahasa Indonesia), color theme (System, Light, Dark, AMOLED), links |

The two log levels are different settings (`config.toml [main]` for the keymint daemon, `injector.toml [main]` for the injector), so both are kept.

`root_kek_seed` and `kak_seed` are deliberately not exposed in the forms.
