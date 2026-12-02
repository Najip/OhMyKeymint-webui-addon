# Status

[README](../README.md) · **English** · [简体中文](zh-CN/status.md)

The same state is shown in three places: while flashing, in the big card at the top of the Main tab (the first tab), and in the module manager.

## OMK states

| Emoji | State | Meaning |
| --- | --- | --- |
| ✅ | Active | OMK is installed, its daemon is running and `config.toml` is readable |
| 🔄 | Needs restart | OMK was just installed. Reboot so it starts and creates its config. Every tab that edits OMK is greyed out and locked until then; the status cards and Settings still work |
| 💤 | Inactive | The original OMK is installed but not running: it is disabled in the manager, or its daemon is stopped |
| 🔍 | No OMK found | OMK is not installed (or is scheduled for removal) |
| ⚠️ | Error | Something is wrong: see below |

### Inactive vs error

- **Inactive** is a state you can explain and fix by yourself: it is the genuine OMK, it is just off. Enable it in the manager and reboot, or restart the daemon.
- **Error** means the result cannot be trusted or the check itself failed: a fork is installed, OMK cannot be verified as the original, OMK is running but `config.toml` cannot be read, or the status check could not run. The card says which one.

## Module manager

The module's description in KernelSU / Magisk starts with a one-line status, for example:

`[✅ Active · OMK v1.2.3 · 🟢 RKP-Mfr-Auto-Match] WebUI addon for Oh My Keymint.`

It is refreshed after install, shortly after every boot (`service.sh`), and whenever you open the WebUI or press Refresh status. The module manager can rewrite `module.prop` right after an install, so the line is also put back a few seconds later. If it does not show, run `cat /data/adb/omk_control/status.log` (one line about the last run) and `sh /data/adb/modules/omk_control/status.sh`. If a newer OMK release is found, a short `⬆️ OMK-update: vX` note is added (and `⬆️ WebUI-update: vX (channel)` for this addon, so the two cannot be mixed up).

### Update check

Under Main, **Check for update** asks GitHub for the latest OMK release (only when you press it, nothing runs in the background). Only **full releases** count: drafts, pre-releases and `-pre` tags are ignored. When both version strings can be read as numbers (like `1.2.3` or `v1.2.3`) they are compared and a newer release shows a **Get update** button that opens the release page. If the format cannot be compared, only the latest tag is shown. The note is stored in `/data/adb/omk_control/update.note` and cleared when you are up to date.

### This addon's own updates

**Settings > Updates** does the same for this addon: it compares the installed version with the newest full release of the addon's repository and shows **Get update** when there is one. A `-pre` build you installed counts as older than the full release with the same numbers. The module manager's own update check uses `update.json`, which is written only by full releases.

## Recommended modules

The Main tab also has a card for [RKP-Mfr-Auto-Match](https://github.com/Najip/RKP-Mfr-Auto-Match):

- 🟢 green: installed (or just installed, before the reboot)
- 🟡 yellow: not installed. The **Install** button opens the latest release page in your browser so you can download the zip.

The installer prints the same 🟢 / 🟡 line.
