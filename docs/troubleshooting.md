# Troubleshooting

[README](../README.md) · **English** · [简体中文](zh-CN/troubleshooting.md)

Every error in the WebUI and in the health check (the **Action** button on this module's card) has a code. An error message shows it at the end, like **(UPD-03)**: look it up below. Messages are shown as your root manager's own toast, which cannot be tapped; on a manager without one, the WebUI shows its own message that says **Tap for help**. A tap on that, or on the **Help** button in the update window, opens the help for that code: problems of Oh My Keymint itself open [Oh My Keymint's own FAQ](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md) by qwq233, everything about this WebUI opens the matching section below. Every code is listed here, with the same outside links.

Each group of codes links to the part of the [Technical reference](technical.md) that specifies it.

Still stuck? Turn on the debug log (Settings > Debug log), do what went wrong again, tap **Capture Snapshot**, then **Report Issue**: it opens a pre-filled GitHub issue. Please report there rather than in chats.

| Codes | Area |
| --- | --- |
| [App stopped working after a change](#app-broke) | A banking app crashes, or RCS stops — a reinstall fixes it |
| [Stuck at basic integrity](#basic-only) | Play Integrity passes basic but not device or strong |
| [A provider updated in the module manager](#manager-update) | Play Integrity Fork's installer says PIF Inject will be removed |
| [UPD-01 to UPD-10](#upd-01) | Updates: this module (Settings > Updates), Oh My Keymint (OMK tab) and the Play Integrity provider (Play Integrity tab) |
| [PIF-01](#pif-01) | A Play Integrity provider's own action (Play Integrity tab) |
| [INS-01 to INS-08](#ins-01) | Installing Oh My Keymint or RKP-Mfr-Auto-Match from the Main tab |
| [LNK-01 to LNK-04](#lnk-01) | This WebUI on the Oh My Keymint card |
| [CFG-01 to CFG-03](#cfg-01) | Saving or restoring OMK's settings |
| [KBX-01 to KBX-07](#kbx-01) | Keyboxes |
| [TGT-01](#tgt-01) | Closing changed apps (Targets tab) |
| [TGT-02](#tgt-02) | The boot-state app list (Targets tab, Boot state) |
| [DEV-01](#dev-01) | Developer option |
| [HC-01 to HC-14](#hc-01) | Health card (Main tab, or the Action button when built with it) |

<a id="app-broke"></a>
## An app stopped working after a change

**A banking or payment app crashes on launch, or Google Messages loses RCS, after you changed your setup** — toggled an app in or out of the keystore scope, restarted KeyMint, switched keybox, or changed the spoofed manufacturer. Clearing the app's data or cache does **not** fix it; only a reinstall does.

**Why it happens.** These apps keep encrypted data — logins, tokens, RCS registration — locked to a hardware-backed key in Android Keystore. When the keystore routing underneath the app changes, the key it first created can no longer unlock that data, so the app crashes or the feature stops.

**Why clearing data doesn't help.** That key lives in Android's keystore, tied to the app's identity, not in the app's own data folder. Wiping the app's data leaves the broken key in place, so the next launch hits the same wall.

**The fix.** Uninstall the app completely, then reinstall it and sign in again. Uninstalling deletes the app's keystore key, so a fresh one is created and the app rebuilds its encrypted data. Google Messages re-registers RCS by itself after you reopen it.

**How to avoid it.** The trigger is *changing* things, not a working setup sitting still. Once a setup passes, leave these apps alone:

- In Oh My Keymint, keep banking, payment and Messages apps out of the **Targets** scope — each toggle there force-stops the app, clears its cache and restarts KeyMint, which is the churn that breaks them.
- In RKP-Mfr-Auto-Match, don't add these apps to the spoof list, and avoid needless keybox or manufacturer changes.

<!-- pixel-note:start -->
<a id="basic-only"></a>
## Stuck at basic integrity only

**The Play Integrity check passes basic integrity, but not device or strong, even with a valid keybox in use.** The keybox is usually not the problem here — the device fingerprint the Play Integrity provider (PIF) feeds Google is the deciding part.

**As of 13 December 2026**, device and strong integrity need the **Pixel 11** fingerprint. Older Pixel models pass basic integrity only. Google raises this bar over time, so a model that works today can fall back to basic later. If that happens, check the community for the current recommended model rather than assuming your keybox went bad.

**The fix.** Open the provider's own WebUI (Play Integrity tab > Open WebUI), fetch or set a Pixel 11 fingerprint, then re-check. Also make sure the patch dates the provider reports and the ones Oh My Keymint attests agree (Trust tab): a mismatch there can hold you at basic on its own. Set them to **PIF** and save once, and they stay in step with every new print.
<!-- pixel-note:end -->

<a id="manager-update"></a>
## A provider updated in the module manager

**You updated Play Integrity Fork with the Update button on its card in your root manager, and its installer says "Play Integrity Fix (PIF) module will be removed on next reboot".** That line is Play Integrity Fork's own: it marks the module id `playintegrityfix`, which PIF Inject uses too. While this addon is switched on, it takes that marker back within about 20 seconds, or at the very start of the next boot if you reboot sooner, so PIF Inject stays installed and the provider you picked keeps working. An update made there also never switches on a provider that was off, and a paused one stays paused. What was done is in `/data/adb/omk_control/pif_guard.log`.

Updating PIF Inject there is covered the same way. Two cases are left as they are: a removal you asked for yourself (before the update, or more than about 20 seconds after it), and a **first** install of a provider from the module manager, which may be meant to replace the other one. To keep both, add the second provider from the Play Integrity tab, or press **Keep it** there before the reboot. With this addon switched off in the manager, none of this happens. The Health card's **PIF update guard** row shows whether all of it is in place, and **Deploy guard** puts it there ([HC-14](#hc-14)). Design: [Technical reference, 7.1](technical.md#71-provider-updates-made-outside-the-addon).

## Updates (UPD)

How this part works, and why: [Technical reference](technical.md#7-distribution-and-update-integrity).

### UPD-01
**The download link was refused.** The updater only downloads from this module's own GitHub releases (for Oh My Keymint: qwq233's releases, or the `Canary` release of the fork Najip/OhMyKeymint; for the Play Integrity provider: KOWX712's or osm0sis's releases, or the `Canary` release of the forks Najip/PlayIntegrityFix and Najip-dev/PlayIntegrityFork). A different link means the release list looked wrong. Press **Check for update** again; if it keeps happening, report it.

### UPD-02
**No downloader on this phone.** The module brings its own (`bin/dl.jar`, run with Android's `app_process`). If it is missing, the module was installed from an old zip: flash the latest zip once by hand, then updates work from the WebUI again. The health check shows this as [HC-09](#hc-09).

### UPD-03
**The download failed.** The update window says what each downloader answered. Usually a connection problem: no internet, a VPN, private DNS or an ad blocker or firewall that blocks `github.com` or `objects.githubusercontent.com`. The updater tries 3 times by itself; after that, fix the connection and press **Try again**. If your internet works fine (other apps and the browser load GitHub), use **Internet works fine? Report it**.

### UPD-04
**The downloaded file does not match the SHA-256 GitHub publishes for it.** The file was deleted and nothing was installed. It was damaged on the way or changed in between (a proxy, a captive portal page, a bad connection). Try again, on another network if you can. If it happens again, report it.

### UPD-05
**The downloaded file is not this module** (or not the original Oh My Keymint, or not PIF Inject / Play Integrity Fork with the expected id, name and update link). Nothing was installed. Usually a web page (login or captive portal) came back instead of the zip. Try again on another network; if it keeps happening, report it.

### UPD-06
**No root manager installer found.** The updater installs with KernelSU (`ksud`), APatch (`apd`) or Magisk. If none of them is found, install the zip by hand from your manager, and report it with your manager's name and version.

### UPD-07
**The installer failed.** The update window shows its own output: the last lines say why. Common causes: not enough space, a manager that refuses to install while it is busy, or a module the manager has marked for removal. Reboot and try again; if it fails again, use **Report bug** (it attaches that output).

### UPD-08
**Could not check GitHub for updates.** No internet, or GitHub's API limit was reached (60 checks per hour per network without a login). Wait a while and check again.

### UPD-09
**Could not open the RKP-Mfr-Auto-Match WebUI from the update prompt.** The button only shows when the app in front is a WebUI screen (KernelSU and its forks, APatch, MMRL, WebUI X, KsuWebUI), and it asks that same app to open the other module. Some apps or versions refuse that. Open the module from your manager's module list and update it there.

### UPD-10
**The provider's zip carries the module id of another provider that is installed, and nothing was installed.** A module always lands on its own id, so this build would have taken that provider's place. Play Integrity Fork up to v19 uses `playintegrityfix`, which is PIF Inject's id too; its newer builds, and so the Canary, use `playintegrityfork`. To keep both, pick **Canary** for Play Integrity Fork. If you do want it in the other one's place, the Play Integrity tab says so in that provider's box and offers the install under **More**.

## A provider's own action (PIF)

### PIF-01
**Run action ended with an error.** The action is the provider's own script (its fingerprint update); this addon only starts it and shows what it printed. The output says why: usually no connection to the sites it downloads from, or a page there that changed. Try again later, or use the provider's own WebUI (**Open WebUI**). If it keeps failing, report it to the provider's maintainer with that output, not here.

## Installing Oh My Keymint or RKP-Mfr-Auto-Match (INS)

How this part works, and why: [Technical reference](technical.md#7-distribution-and-update-integrity).

### INS-01
**The download link was refused.** Only the latest release of qwq233/OhMyKeymint or Najip/RKP-Mfr-Auto-Match is downloaded. Try again later; if it keeps happening, report it.

### INS-02
**No downloader on this phone.** Same as [UPD-02](#upd-02): flash the latest zip of this module once by hand.

### INS-03
**Could not read the latest release from GitHub.** No internet, or GitHub's API limit was reached. Wait a while and try again.

### INS-04
**The latest release has no zip to install.** The release may still be uploading. Try again later, or install it by hand from the project's Releases page.

### INS-05
**The download failed.** See [UPD-03](#upd-03).

### INS-06
**The downloaded file is not the expected module.** For Oh My Keymint it must be the original by qwq233 (author and update link are checked); for RKP-Mfr-Auto-Match the one by Najip. Nothing was installed. Try again; if it keeps happening, report it.

### INS-07
**No root manager installer found.** See [UPD-06](#upd-06).

### INS-08
**The installer failed.** Nothing else was changed (another keystore injector is only switched off after a successful install). Check `/data/adb/omk_control/tee_setup.log`, reboot and try again.

## WebUI on the Oh My Keymint card (LNK)

How this part works, and why: [Technical reference](technical.md#5-webui-binding-to-the-oh-my-keymint-card).

### LNK-01
**Oh My Keymint is not installed.** There is no card to put this WebUI on. Install Oh My Keymint first (Main tab).

### LNK-02
**This module's WebUI files are missing.** Flash this module's zip again.

### LNK-03
**Another WebUI is on the Oh My Keymint card and could not be moved aside.** Usually Tricky Addon's. Switch the link off and on again; if it stays, reboot and try again.

When the Oh My Keymint module brings its own WebUI (some forks do, e.g. the ITxiao6666 variant), that WebUI is never moved aside: its card keeps it and this WebUI stays on its own card. That is on purpose, not an error. An older version of this addon that had taken it over gives it back when this WebUI opens or at the next boot.

### LNK-04
**Linking failed.** Something refused to change the card (often a manager that was installing at the same time). Reboot and try again.

## Saving settings (CFG)

How this part works, and why: [Technical reference](technical.md#4-configuration-as-shared-state).

### CFG-01
**A file could not be written.** OMK's config files are created by OMK on its first start: if OMK has not run yet, start it (reboot) first. Otherwise check that `/data/misc/keystore/omk` exists and that the phone is not out of space.

### CFG-02
**A backup could not be restored.** The backup may have been removed. Open the Raw tab to check the current file, or save your settings again.

### CFG-03
**The Raw tab did not save injector.toml, because Oh My Keymint would reject it.** The original OMK accepts only the settings its [configuration guide](https://github.com/qwq233/OhMyKeymint/blob/master/docs/CONFIGURATION.md) lists. With any other setting it refuses the whole file and sends no app through it, so Play Integrity and attestation checks fail. The message names the settings to remove. Forks are not checked, because they may have settings of their own. See also [HC-13](#hc-13).

## Keyboxes (KBX)

How this part works, and why: [Technical reference](technical.md#6-keybox-handling).

### KBX-01
**The keybox could not be written.** See [CFG-01](#cfg-01); the keybox goes to `/data/misc/keystore/omk`.

### KBX-02
**This is not a keybox the WebUI can read.** It must be a keybox XML (plain, base64 or hex) with a private key and a certificate chain. Check that you picked the right file.

More: [Oh My Keymint FAQ: What makes a keybox valid?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid)

### KBX-03
**The keybox repository page reported an error.** Try again later, or import from a file.

### KBX-04
**The keybox could not be removed from the library.** Reboot and try again.

### KBX-05
Design: [Technical reference, 6.2](technical.md#62-inspection).

**The keybox was saved but not used**, because it is expired, revoked or incomplete (the message says which). Pick another keybox.

More: [Oh My Keymint FAQ: Why does a detector say that the certificate is expired or revoked?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#why-does-a-detector-say-that-the-certificate-is-expired-or-revoked) · [Android key attestation](https://developer.android.com/privacy-and-security/security-key-attestation)

### KBX-06
**Downloading a keybox from a link or a saved source failed.** Check the link in a browser, and your connection.

### KBX-07
**Taking a keybox straight from the repository failed.** The message is the repository's own answer: an HTTP status with its error text, or the title of the page it sent back (a challenge page, for example). The keybox list keeps working. Try another keybox, or open the repository page by hand with **From Repo**.

## Targets (TGT)

How this part works, and why: [Technical reference](technical.md#8-target-list-maintenance).

### TGT-01
**The changed apps could not be closed.** The message shows why (usually the WebUI lost root access). Your target list was saved anyway. Close the apps by hand (recent apps, or App info > Force stop) and open them again, as Oh My Keymint's [configuration guide](https://github.com/qwq233/OhMyKeymint/blob/master/docs/CONFIGURATION.md) asks after changing app routing.

### TGT-02
**The boot-state app list could not be applied.** The Targets tab's **Boot state (RKP)** switch edits RKP-Mfr-Auto-Match's list of apps that get the green RKP boot state (`/data/adb/rkp_mfr_auto.vb_apps`) and hands it to that module's loaded kernel object (`rkpvb_lkm.sh sync`). The message shows the step that failed: writing the list (root access, storage) or handing it over. The list file may still have the change: open RKP-Mfr-Auto-Match's WebUI, Apps tab (the Boot state switch under each app), to check it, and see its own help (RKP-08) for the kernel patch.

## Developer option (DEV)

How this part works, and why: [Technical reference](technical.md#32-the-command-bridge-and-its-consequences).

### DEV-01
**The log could not be saved to Download.** Check that the phone is not out of space and that `/sdcard/Download` exists.

## Health check (HC)

How this part works, and why: [Technical reference](technical.md#9-health-check-as-a-decision-procedure).

### HC-01
**Oh My Keymint is not installed.** Install it from the Main tab (the **Install** button downloads the original from GitHub).

More: [Oh My Keymint FAQ: How should I install OMK?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#how-should-i-install-omk)

### HC-02
**Oh My Keymint is switched off** in the module manager. Switch it on and reboot.

More: [Oh My Keymint FAQ: What happens if I disable or uninstall OMK?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-happens-if-i-disable-or-uninstall-omk)

### HC-03
**Oh My Keymint is on, but its service is not running.** Reboot. If it still does not run, check that no other keystore injector is on ([HC-08](#hc-08)) and look at OMK's own log.

More: [Oh My Keymint FAQ: What should I check first when OMK appears not to work?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-should-i-check-first-when-omk-appears-not-to-work)

### HC-04
**Oh My Keymint has not created its config yet.** It does on its first start: reboot once after installing it.

More: [Oh My Keymint FAQ: Where are the active settings?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#where-are-the-active-settings)

### HC-05
**A config file is missing** (`config.toml` or `injector.toml`). Reboot so OMK creates it again; if it stays missing, reinstall OMK.

More: [Oh My Keymint FAQ: Where are the active settings?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#where-are-the-active-settings)

### HC-06
**The TEE keybox file looks incomplete.** Import it again on the Keybox tab.

More: [Oh My Keymint FAQ: What makes a keybox valid?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid)

### HC-07
**The StrongBox keybox file looks incomplete.** Import it again, or remove it so StrongBox follows the TEE keybox (that is normal and optional).

More: [Oh My Keymint FAQ: What makes a keybox valid?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid) · [Android Keystore, StrongBox](https://developer.android.com/privacy-and-security/keystore)

### HC-08
**Another keystore injector or keybox module is switched on** (Tricky Store, TEESimulator, a keybox manager, ...). Two injectors fight each other, and a keybox module hands its keybox to another engine. Only the original Oh My Keymint should be on: switch the others off with the fix button in the Health check (Undo is there too) and reboot. Until then, editing OMK's settings stays locked and the Main tab shows a red card.

More: [Oh My Keymint FAQ: Can I use OMK with other root or KeyStore modules?](https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#can-i-use-omk-with-other-root-or-keystore-modules)

### HC-09
**The built-in downloader is missing.** See [UPD-02](#upd-02).

### HC-10
**Some of this module's files are missing.** Flash this module's zip again.

### HC-11
**More than one Play Integrity provider is switched on** (for example PIF Inject and Play Integrity Fork). They change the same settings and get in each other's way. On the Health card, **Choose which to keep** switches the others off (the manager's own toggle, nothing is removed; **Undo** until you reboot), then reboot.

### HC-12
**A fix on the Health card did not work.** The message says why (for example, the module is gone, or it is one the card never switches off: Oh My Keymint, this addon, RKP-Mfr-Auto-Match). Switch it in your module manager instead, then press **Refresh**.

### HC-13
Design: [Technical reference, 4.3](technical.md#43-the-injector-guard).

**Oh My Keymint rejects its injector.toml, so it sends no app through itself.** Play Integrity drops to BASIC and apps like Duck Detector see an unlocked bootloader. Usually this happens after switching from an OMK fork: the fork wrote settings that the original OMK does not know, and the original refuses the whole file. Rebooting does not help.

Press **Remove unknown settings** on the Health card. It backs up the file to `/data/adb/omk_control/backup`, keeps only the settings OMK documents (your app list and switches stay), then restarts OMK's injector, Play Store and Play services. No reboot is needed. Then press **Check integrity**.

The module also does this by itself at every boot and every install or update of this addon (only with the original OMK; forks are never touched, and this step never changes config.toml). The log is `/data/adb/omk_control/guard.log`.

### HC-14
Design: [Technical reference, 7.1](technical.md#71-provider-updates-made-outside-the-addon).

**The guard for Play Integrity provider updates made in the module manager is not fully in place, or such an update has not been repaired yet.** Updating Play Integrity Fork with the Update button on its card in your root manager marks PIF Inject for removal, and any update there switches a provider on that was off ([why](#manager-update)). The guard takes that back: a small monitor within about 20 seconds, and a boot script before the manager deletes anything if you reboot sooner. The row says which part is missing: the boot script (missing or from an older version), the monitor (not running, or started by a version without the guard), or the record of how your providers stand. With **❌**, an update from the module manager is still waiting for its repair: deploy now, before you reboot, or PIF Inject may be gone after it.

Press **Deploy guard** on the Health card. It puts the boot script in place, repairs a waiting update and records the providers as they are, and restarts the monitor when it does not run the guard. Nothing is switched or removed apart from that repair, and pressing it again changes nothing. When the guard was installed after the update (this addon updated in between), a removal counts as the installer's only when it was made within that update. The log is `/data/adb/omk_control/pif_guard.log`.
