# Status

[README](../README.md) · **English** · [简体中文](zh-CN/status.md)

The same state is shown in three places: while flashing, in the big card at the top of the OMK tab (the second tab; Main shows it as one line), and in the module manager.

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
- **Error** means the result cannot be trusted or the check itself failed: OMK is running but `config.toml` cannot be read, or the status check could not run. The card says which one.

## Module manager

The module's description in KernelSU / Magisk starts with a one-line status, for example:

`[✅ Active · OMK v1.2.3 · 🟢 RKP-Mfr-Auto-Match] WebUI addon for Oh My Keymint.`

It is refreshed after install, shortly after every boot (`service.sh`), and whenever you open the WebUI or press Refresh status. The module manager can rewrite `module.prop` right after an install, so the line is also put back a few seconds later. If it does not show, run `cat /data/adb/omk_control/status.log` (one line about the last run) and `sh /data/adb/modules/omk_control/status.sh`. If a newer OMK release is found, a short `⬆️ OMK-update: vX` note is added (and `⬆️ WebUI-update: vX (channel)` for this addon, so the two cannot be mixed up).

### Update check

Oh My Keymint updates come on one of two channels, picked with **Oh My Keymint updates** on its card (saved with the other WebUI choices, `omkchannel=` in `webui_prefs`):

- **Release** (default): qwq233's releases, checked against OMK's own update link, the `update.json` on the `changelog` branch of qwq233/OhMyKeymint, the same file your module manager reads. So when the manager shows an OMK update, the WebUI shows it too: it looks once each time it opens (one small file, not the GitHub API).
- **Canary (daily)**: a daily build of qwq233's newest commit from the fork [Najip/OhMyKeymint](https://github.com/Najip/OhMyKeymint/releases/tag/Canary) (one rolling pre-release tagged `Canary`, built about two hours after qwq233 usually stops committing, only when there is a new commit). The code is **unmodified**: only the version (`<version>-<commit>-Canary`) and the update link (that release, so the manager's own update button stays on Canary) change; the versionCode stays OMK's own commit count. It counts as the original OMK, not as a fork. Picking it shows a short note that says so in bold and says to send reports to the Oh My Keymint maintainer (qwq233), with the commit; its **Dismiss** button closes it for good (`/data/adb/omk_control/omk_canary_ack`). The Canary release is read from the GitHub API when the WebUI opens only while Canary is picked.

Everything about OMK updates sits in one **Oh My Keymint updates** card under the OMK status on the OMK tab, laid out like the Settings updater: the channel, the installed and the latest version, and the update button right next to **What's new** and **Check for update** (which asks both channels). Versions are compared by `versionCode`, so the `-<commit>` part of OMK's tags (`1.3.0-7742865`) does not matter. Its button is **Update OMK to …**, **Update to the newest Canary**, or **Switch to Canary** / **Switch to Release …** when the other channel is installed. **What's new** shows, on Canary, qwq233's commits the build was made from (each linking to that commit in qwq233/OhMyKeymint), and on Release, OMK's own changelog (the `changelog` link of that `update.json`; if it cannot be read, the notes of the GitHub release).

The update (tap twice) runs in the same update window as this addon's own updates: progress bar, live output, the SHA-256 GitHub publishes for the zip, and a check that it is qwq233's original or its Canary (id, author and update link). Your manager's installer does the install. Then it is applied live the way qwq233's own hot-update tool does it: when nothing that only runs at boot changed (`sepolicy.rule`, `post-fs-data.sh`, `service.sh`, `daemon`, `daemon-injector`) and OMK is running, the new files are put in place and OMK's daemons are asked to restart KeyMint and the keystore injector (`/data/adb/omk/restart.all`); the card then refreshes and nothing closes. Otherwise (a boot part changed, OMK was not running, or it did not take the restart) the window asks for **Reboot device** or **Reboot later**. A first install always needs the reboot. The installer output is kept in `/data/adb/omk_control/omk_update.log`. The note on the module card (`⬆️ OMK-update: …`) is stored in `/data/adb/omk_control/update.note` and cleared once you are up to date.

### This addon's own updates

**Settings > Updates** does the same for this addon: it compares the installed version with the newest full release of the addon's repository and shows **Get update** when there is one. A `-pre` build you installed counts as older than the full release with the same numbers. The module manager's own update check uses `update.json`, which is written only by full releases.

## Recommended modules

The Main tab also has a card for [RKP-Mfr-Auto-Match](https://github.com/Najip/RKP-Mfr-Auto-Match):

- 🟢 green: installed (or just installed, before the reboot)
- 🟡 yellow: not installed. The **Install** button opens the latest release page in your browser so you can download the zip.

The installer prints the same 🟢 / 🟡 line.
