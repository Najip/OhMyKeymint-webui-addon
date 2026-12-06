# Notes

[README](../README.md) · **English** · [简体中文](zh-CN/notes.md)

## Reboots

Nothing in this module needs a reboot to install or use. Config changes apply with the restart buttons (OMK's documented `persist.sys.omk.restart.*` properties, with `/data/adb/omk/restart.*` marker files as fallback). The only case that needs a reboot is switching `vb_key` or `vb_hash` back from `random` to `auto`; the UI shows a Reboot banner after saving that.

## Hot install

`customize.sh` swaps the WebUI into `/data/adb/modules/omk_control` through a staging folder (the old WebUI stays if the swap fails), writes `module.prop` last, then clears the manager's pending-update marker. If the live copy fails it says so and asks for a reboot instead. Same approach as RKP-Mfr-Auto-Match.

## Opening the WebUI

The first screen needs only one root shell: the two config files, this module's version, OhMyKeymint's status, the card link and a few system properties are read together, and the Main tab appears. The slower checks (other keystore injectors, the Play Integrity module check, app names, the keybox library) load after the page is open, with a small rotating icon at the bottom right; their cards show "Checking…" until then. Nothing is fetched from the internet while the WebUI opens: GitHub is only asked when you press a check or install button.

## What runs at boot

The module has no native libraries and no mounts. Its boot script, `service.sh`, does four small things. It puts this WebUI back on the Oh My Keymint card if you linked it there (see below), it records which Play Integrity and Zygisk modules are switched on at boot (`pif_check.sh snapshot`, so the Main tab can tell when a restart is still needed), it waits for the boot to finish and refreshes the status line in the module description (`status.sh`, which only rewrites the `description=` line of this module's own `module.prop`). And it starts a small background monitor, `autotarget.sh`, for the **Add new apps automatically** switch (see below). Two small safety steps can also change one of OMK's files, each with a backup first: the config guard ([HC-13](troubleshooting.md#hc-13)) and [keeping app logins](#keeping-app-logins-across-a-keybox-change). Nothing else runs.

## WebUI on the Oh My Keymint card

The manager opens `<module>/webroot` for a module's card. Oh My Keymint has none, so its card has no WebUI. Tricky Addon (`TA_utl`) fills that gap: at every boot it links its own folder to `/data/adb/modules/oh_my_keymint/webroot` when nothing is there yet. This module can do the same with its own WebUI (`link.sh`, used by the installer and by the **WebUI on the Oh My Keymint card** card on the Main tab):

- **Linked, not copied.** The entry is a symbolic link to this module's `webroot`, so updating this module updates what the OMK card opens.
- **Whatever was on the card is remembered** (Tricky Addon's link, or a real folder if a future OMK ships one) and put back when you switch the link off, and when this module is uninstalled. OMK's own files are never touched; only that one `webroot` entry changes. It is one switch that follows the last state, with no reboot needed.
- **Kept across boots.** If Tricky Addon or an OMK update changes the card, `link.sh sync` (at boot and again after the boot has finished) puts ours back, as long as the link is switched on.
- **Tricky Addon is never removed by this module.** Its row on the card shows only while Tricky Addon is really installed; if you uninstall it by hand, that part disappears. If you install it again later, `link.sh` notices (it was absent at the last look and is present now), switches our link off and gives this module's own card its WebUI back, so the Open button returns. Tricky Addon's own boot linking then fills the OMK card as usual. A **Replace Tricky Addon's WebUI with this one** button on the card links ours again without removing Tricky Addon; switching off, or uninstalling this module, gives Tricky Addon's link back. Its uninstaller deletes any `webroot` link on the OMK card, ours included, and the next boot puts ours back.
- **OMK installed from here.** When the installer or the Main tab installs the original OMK, the link is made once OMK's folder exists (right away, or at the next boot), unless you chose "separate" before. OMK's files, config, keyboxes and update link (qwq233 upstream) are never touched: only the `webroot` entry and the `description=` line on its card change, and both are put back when the link is switched off. See [Install](install.md).
- The choice is the file `/data/adb/omk_control/link_omk` (`1` = linked, `0` = separate).
- **This module's own card while linked** has no WebUI (no Open button; the manager shows Open only for a module with a `webroot`, so our files are kept in `webui` meanwhile). Its description is one short line: "🔗 Default WebUI of Oh My Keymint (open it from that card) · ✅ Active · 🟢 RKP-Mfr-Auto-Match". Switching the link off, uninstalling OMK or uninstalling this module puts everything back, so the WebUI is never left unreachable.
- **The OMK card's description** also shows our status line while linked (for example "[🧩 WebUI addon · ✅ Active · 🟢 RKP-Mfr-Auto-Match] Custom keystore implementation…"), as this module's own card does. Only the `description=` line of OMK's `module.prop` changes. The original text is saved and put back when you switch the link off, and when this module is uninstalled. If OMK is updated meanwhile, the new text from OMK is kept as the original, and the restore never overwrites a description that is not the one we wrote. OMK's **Open** and **Uninstall** buttons are the manager's and always act on OMK itself.

## Updates (Settings)

The **Updates** card in Settings is the same whether the WebUI is opened from this module's own card or from the Oh My Keymint card. There is no uninstall button in the WebUI: remove the module in your module manager as usual (at the next reboot `uninstall.sh` gives the Oh My Keymint card back its previous WebUI link and its own description, and deletes `/data/adb/omk_control`).

- **Channel** dropdown: **Release** (default, full releases only), **Pre-release** (newest release or pre-release) or **Canary (CI)** (the newest build of the main branch, may be broken). The choice is remembered in the WebUI.
- **Check for updates** asks GitHub (two requests, no login) about all three channels at once and marks the ones with something newer, for example "Release · available". The channel you picked decides what the **Update to vX** button installs and what "⬆️ WebUI-update: vX (channel)" shows in the description of both cards (OhMyKeymint updates show as "⬆️ OMK-update: vX").
- **Update to vX** (asks you to tap twice) opens an update window on top of everything (the page stays visible behind it, faded, and cannot be touched until the update is over). It shows one progress bar with a percentage: the download (real bytes of the zip), then the install, and after a hot update the countdown that closes the manager, with the seconds counting down. Under the bar, the live output: which downloader is tried and what it answered, then the installer's own lines. After the download, the zip is compared with the SHA-256 GitHub publishes for that file; if it does not match, the file is deleted and nothing is installed (the output shows both values). If it fails, the bar turns red with the reason and the output stays. The bar glides instead of jumping (a small zip downloads in a blink), drawn by the GPU; on phones with 4 cores or fewer, or 2 GB of memory or less, it draws at 30 frames per second, and the progress is read less often when the phone is slow. A connection problem is retried by itself (3 tries in all, with a short wait shown in the bar); if all fail, **Try again** unlocks after 30 seconds, to give time to fix what blocks GitHub (internet, VPN, private DNS, an ad blocker or firewall), and a small **Internet works fine? Report it** link is there in case it is on our side; any other failure that happens twice in a row asks you to report it, with a **Report bug** button that opens a pre-filled GitHub issue including that output. It downloads the zip, only from this addon's own GitHub release downloads, checks that it really is this module, and runs the manager's own installer on it (KernelSU, APatch or Magisk). The installer asks no volume key questions in this case and keeps your earlier choices (linked or separate, Tricky Addon left alone). The last lines of the installer output are shown on the card. When it is done a message tells you how it ended: **hot** (live right away; the manager keeps a cached copy of the module list, so after an 8 second countdown the WebUI closes the manager app for you, and you open it again to see the new version; **Cancel** keeps it open, **Close now** skips the wait; only a known root manager is ever closed, anything else just closes the WebUI) or **reboot needed** (a **Reboot device** button appears; the manager finishes the install at the next boot, which only happens if the hot install could not be done). Nothing else is installed or run.
- **Check for updates when the WebUI opens** (switch, **off** by default; the file `/data/adb/omk_control/update_autocheck`). When on, the WebUI checks in the background after it has loaded, for the channel you picked, at most every 6 hours: the last answer is kept in `update_cache.json` and reused while it is fresh and the installed version has not changed (GitHub allows only 60 checks an hour per network without a login). A failed check says nothing.
- **Update prompts on Main.** When a check (by the button or when the WebUI opens) finds a newer version on your channel, a card shows at the top of Main: "⬆️ WebUI update vX (channel) is available" with **Update** (the same update window, tap twice), **Later** (hides it until a newer version comes; remembered in `update_later`) and **What's new** (the release page). Oh My Keymint's own update link is still checked every time, and a newer OMK shows the same kind of card.
- **RKP-Mfr-Auto-Match prompt.** When RKP-Mfr-Auto-Match is installed and its own WebUI found an update (its note `/data/adb/rkp_mfr_auto.update.note`), Main shows that too, with **Open its WebUI** instead of Update: it updates from its own WebUI. The button only shows when the app in front is a WebUI screen, and it asks that same app to open the other module, so it follows the manager you use, also after you switch: KernelSU, KernelSU Next, SukiSU Ultra, ReSukiSU / BakaSU, APatch, MMRL, WebUI X, KsuWebUI, or a build of one of them with another package name (`crosswebui.sh`). If the app refuses, a message (UPD-09) says to open it from the module list. The RKP WebUI does the same the other way round.
- **Where canary builds come from.** GitHub only lets a logged-in user download the files of a CI run, which a phone cannot do. So every CI build of the main branch is also attached to one public pre-release named **canary** (its tag moves to the newest commit and the previous zip is replaced). The WebUI reads that release, and compares its `versionCode` (a time stamp) with the installed one, so a canary is never offered as a downgrade. You can also flash that zip by hand from the Releases page.

## Add new apps automatically

The switch in the Targets tab is **on by default**. While it is on, `autotarget.sh` checks the list of installed apps whenever Android changes `/data/system/packages.list` (it looks at the file's time every 20 seconds, which costs next to nothing) and adds each newly installed app to the `scoop` list in `injector.toml`. OMK reloads that file by itself, so no restart is needed.

- The first run only records which apps are installed. Apps that were already there are never added, and neither are apps you install while the switch is off.
- Skipped: the apps in the bundled exclude list (`exclude.list`, the same list the **Deselect unnecessary** button uses) and Xposed/LSPosed modules.
- It does nothing until OMK has created `injector.toml`, and it stops by itself when the module is disabled or removed.
- Every change first copies the file to `/data/adb/omk_control/backup/injector.toml.auto.<time>` (the newest 20 are kept), and the file is checked before it replaces the old one. If the `scoop` array cannot be read safely, the file is left alone.
- The apps it added are listed in `/data/adb/omk_control/auto_target.log` and shown under the switch. The switch itself is the file `/data/adb/omk_control/auto_target` (`0` = off).
- If you save the target list while the monitor adds something, the save keeps what the monitor added.
- Apps you uninstall stay in the list, so they apply again as soon as you reinstall them. You can also add an app that is not installed yet by its package name (**Add an app that isn't installed yet** in the Targets tab).
- An app you switched off yourself stays off when you reinstall it: saving the target list remembers it in `/data/adb/omk_control/auto_skip.list`, and the monitor skips it. Switch it on again to undo that.

## Saving before first start

OMK creates `config.toml` and `injector.toml` itself on its first start and puts generated secrets in them, so this addon never creates them. Until then the editing tabs are greyed out and locked (also while OMK is not installed), and the UI says why. Status and Settings stay usable.

## Keeping app logins across a keybox change

By default Oh My Keymint deletes every app key that the previous keybox certified as soon as the keybox changes (its setting `retire_stale_keybox_bound_keys`, in OMK 1.2.5 and newer). Banking apps and other apps with fingerprint login then ask for login or registration again.

This addon switches that setting off once for each Oh My Keymint install, the first time it sees it, so a keybox change no longer deletes those keys. After that the setting is yours:

- It changes one word on one line of `config.toml` (`true` becomes `false`), and only when OMK wrote that line itself. Nothing is added, nothing else in the file is touched, and a copy of the file goes to **Tools > Backups** first. The installer says so when it did it; the log is `/data/adb/omk_control/guard.log`.
- The first time means: when this addon is installed or updated, at boot, or when the WebUI opens, whichever comes first with the setting there. When OMK is not installed yet, or is older than 1.2.5, there is nothing to switch, and it is done as soon as the setting exists.
- It is done once. The addon remembers the Oh My Keymint install by a short fingerprint of the secret seed OMK made for itself (`/data/adb/omk_control/keepkeys_done`: 16 characters of a hash, never the seed). Later updates, reboots and WebUI visits leave the setting as it is. Only an Oh My Keymint with a new seed (wiped and installed again) gets the fix once more.
- Switching it off deletes nothing. Keys made earlier keep the certificate of the keybox that was active then.
- You can switch it back on in the **Settings** tab: the last card, **App logins when the keybox changes**, is folded shut so nobody changes it in passing. Open it; the switch is locked until you tick the box above it, which says what switching it on does. It then stays as you set it, and the Keybox tab shows a warning for as long as it is on. Mind that Oh My Keymint then deletes the keys kept meanwhile, the next time it starts or reloads the keybox.
- Keys that were deleted before cannot be brought back, and a few apps still ask after a keybox change because they also check on their server.

## Debug log (Settings)

Off by default. While the switch is on, the helper scripts note what they do (link, keystore injector, update, install) in `/data/adb/omk_control/debug.log`; the log is kept small (about 200 KB). **Capture Snapshot** adds a block of diagnostics even with the switch off: module versions, device and ROM, root manager, the OhMyKeymint state, other keystore engines and whether they are on, the link state, the Play Integrity provider, whether the phone reports StrongBox, and the **names and sizes** of OhMyKeymint's files. It never contains file contents: no keybox, no target list. **Report Issue** (needs the switch on) makes a snapshot and opens the GitHub bug report form in your browser with the version, device, root manager, OhMyKeymint, engines, Play Integrity provider and the end of the log filled in; nothing is sent until you post it on GitHub. The log stays in the module's private folder and goes out only through Report Issue. Viewing, copying and saving the log are developer tools (below), so problems get reported as GitHub issues and not as logs in chats.

## Developer option (hidden)

Like bindhosts: tap the OhMyKeymint status card on the Main tab 5 times within 2 seconds. A toast says the developer option is on, and **Settings > Debug log** shows the log tools: the log viewer, **Refresh**, **Copy**, **Clear** and **Save log to Download**. They are for developers only: the option is not saved and is gone when the WebUI is closed, and turning on the debug log does not show it. The button stays greyed out until you turn on the debug log; no reboot is needed. It writes one text file, `Download/omk-webui-addon-log-<date>-<time>.txt`, with: how long opening the WebUI took and each check on its own (each in its own root shell), the WebView and root manager, OhMyKeymint and link state, a fresh snapshot, the whole debug log, the last updater and installer output, the module's file list, and what the phone still has from before the debug log was on (filtered logcat since boot, running processes, auto-target log). File names and sizes only, never keybox, config or target contents. 

**Capture Snapshot** is different: it only adds one block of current status to the debug log inside the module.

## Health check

The **Health** tab (second, after Main) checks the Oh My Keymint setup (`healthcheck.sh`, not a Play Integrity check). It runs in the background each time the WebUI opens: the table is there at once and each of the 11 rows fills in as its test answers (⏳, then ✅ ⚠️ ❌ ➖). The summary ("All good", or "2 to check · 1 to fix") is also one line on Main (tap it to open the tab), and the tab name shows a count while something needs a look (for example "Health ❌2"). When the WebUI opens the tests run straight through; **Refresh all** runs them again one by one (half a second each), and the **↻** next to each row checks only that row again (after a fix, only the rows it can change are checked again); **Copy report** puts the table on the clipboard as text for a GitHub issue. Keybox contents are never shown.

Rows: Oh My Keymint (installed, the original), its service, config files, TEE keybox, StrongBox keybox (only shown when you have set one), other keystore injectors, Play Integrity providers, the WebUI link, the downloader, module files, and RKP-Mfr-Auto-Match. When RKP-Mfr-Auto-Match is installed the row shows what it reports (for example "Manufacturer props match your keybox (Google)", or that it needs Zygisk). RKP-Mfr-Auto-Match reads the keybox only at boot or on its Hot Apply, so after you apply, restore or remove a keybox here the WebUI runs its Hot Apply right away (when it is installed and on), then checks the keybox and RKP rows again; if it still has not picked the keybox up, the row offers **Apply keybox in RKP**. When it is not installed, the row recommends it with an **Install** button.

Fix buttons, where there is one: **Install Oh My Keymint**, **Switch it on** (OMK switched off), **Reboot now**, **Open Keybox tab**, **Switch off <injector>**, **Choose which to keep** (several Play Integrity providers on: pick one, the others are switched off), **Open Updates** (repair by updating), **Open RKP WebUI** (when the app in front can open it), and **Help** for each code ([HC codes](troubleshooting.md#hc-01)). Buttons that change something ask for a second tap. Fixes only use the module manager's own on/off toggle: nothing is removed, and Oh My Keymint, this addon and RKP-Mfr-Auto-Match are never switched off. The changes are listed in `/data/adb/omk_control/health_changes` until the next boot: the card shows "n changes take effect after a reboot" with **Undo** (switches back on what a fix switched off) and **Reboot now**.

## Action button (health check)

**Off in current builds.** The script is kept in `extras/action.sh`; a build carries it only while `.github/action-button` says `on` (switch it with the **Toggle Action button** workflow, which also starts a canary build). A hot install of a build without it removes the old copy, so the button goes away. When it is on:

The **Action** button on this module's card runs a short health check of the Oh My Keymint setup (not a Play Integrity check). One line per test, ✅ passed, ⚠️ worth a look, ❌ failed, ➖ not used: OhMyKeymint installed and the original one, running, config files, TEE keybox complete, StrongBox keybox (optional; when it is set, the check also says that detectors may still flag it), no other keystore injector switched on, this WebUI on the OhMyKeymint card, the built-in downloader, the module's own files, and the recommended RKP-Mfr-Auto-Match. The checks show up one by one, one per second. Keybox contents are never shown. When they are done the screen says it closes in 10 seconds, counted from that moment, and closes by itself (APatch closes it on its own; on KernelSU, KernelSU Next, SukiSU, Magisk and MMRL one Back press is sent while the manager is still in front). Close or Back closes it right away.

## Downloads

Stock Android has no `curl` or `wget` for shell scripts, so updates and installs from GitHub use the module's own tiny downloader, `bin/dl.jar` (about 3 KB, source in `tools/dl`, written for these modules). It runs with Android's built-in `app_process` and uses the phone's own HTTPS stack and system certificates, so nothing third-party is bundled. Only `https` is allowed, also for redirects. If it fails, `curl`, the root manager's busybox `wget` and a `wget` on the PATH are tried. A failed download says what each one answered, for example `nodownload: dex: UnknownHostException ...`.

## Tests

Run the helper tests with `./build.sh` (it runs them before zipping) or by hand:

```
node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && node tests/version.test.js
sh tests/omk_check.test.sh && sh tests/uninstall.test.sh && sh tests/status.test.sh
```

CI runs them too. None of this has been tested on every device or OMK version: try it on a spare setup first.
