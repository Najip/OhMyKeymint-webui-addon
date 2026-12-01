# Install

[README](../README.md) · **English** · [简体中文](zh-CN/install.md) · [Bahasa Indonesia](id/install.md)

## Requirement

The original [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint) module (GitHub user qwq233, module author James Clef) must be installed first. The installer prints the detected state (see [Status](status.md)) and refuses to install when:

- Oh My Keymint is not installed (or is scheduled for removal).
- A fork is installed (the author or `updateJson` in its `module.prop` is not the original's).
- It cannot be verified as the original (no update link in its `module.prop`).

OMK installed in the same session still counts, even before the reboot: the installer also looks at the manager's pending-update folder. The WebUI is then ready right away, but OMK only creates `config.toml` and `injector.toml` on its first start, so every editing tab stays greyed out and locked until you reboot once.

The check only reads `module.prop`, so a fork that copies the original's author and update link cannot be told apart.

## Install

1. Get a zip from a release or GitHub Actions (see [Build and release](build.md)), or run `./build.sh`.
2. Flash the zip in KernelSU (or Magisk with a WebUI host such as WebUI X). It installs hot: the WebUI is available right after the first install, and updates apply live too.
3. Open the module's WebUI from the module list.

## Languages

The WebUI follows the system language by default: English, Chinese (简体中文) or Indonesian (Bahasa Indonesia). Pick one manually under Settings. English is the fallback.

## Questions during install

The installer reads the volume keys (10 seconds each, counted down on screen from the moment the question is shown; no key press takes the default). `[+]` is Volume UP and `[-]` is Volume DOWN.

- **Tricky Addon found** (module id `TA_utl`): *Remove it?* Volume DOWN `[-]` = yes, Volume UP `[+]` = no, no key = **yes**. Removal is the manager's own, so Tricky Addon goes away at the next reboot and can be undone before that (Main tab, or keep it with Volume UP now). Tricky Addon puts its own WebUI on the Oh My Keymint card, which gets in the way of this one.
- **WebUI on the Oh My Keymint card.** Oh My Keymint has no WebUI of its own, so when its card is empty (or only holds Tricky Addon's link that is being removed) this WebUI is **linked there right away, without a question**. If something else is on the card, or you earlier chose to keep it separate: Volume UP `[+]` = linked (the default WebUI of the OMK card), Volume DOWN `[-]` or no key = separate (only on this module's own card). While linked, this module's own card has no Open button and shows one short line: default WebUI of Oh My Keymint, open it from that card, plus the status; switching the link off brings the Open button back. You can change it later on the Main tab.

## Uninstall

Remove the module in your manager and reboot. `uninstall.sh` first gives the Oh My Keymint card back what it showed before (Tricky Addon's link, a WebUI OMK shipped itself, or nothing) and its own description text, then deletes `/data/adb/omk_control` (backups, keybox library, notes) and any leftover staging folders. OMK's own files in `/data/misc/keystore/omk/` are never touched, so your config and the active keybox stay as they are.
