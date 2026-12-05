# Install

[README](../README.md) · **English** · [简体中文](zh-CN/install.md)

## Requirement

This WebUI edits the original [qwq233/OhMyKeymint](https://github.com/qwq233/OhMyKeymint) module (GitHub user qwq233, module author James Clef). **The WebUI is installed anyway**; the installer prints the detected state (see [Status](status.md)), and while OMK is missing (or scheduled for removal) the WebUI stays greyed out. You can install the original from the Main tab (see below) or with the manager.

A fork that keeps OMK's module id, or an OMK that cannot be verified as the original (no update link in its `module.prop`), is fine to use: the WebUI works and says which one it found. It is made for the original, so settings only a fork has are not shown, and the automatic repair of `injector.toml` never touches a fork's file.

### Why it installs without OMK

- **It is a separate module.** It has its own files and card, and it never replaces or patches anything in OMK. So nothing in the install needs OMK to exist, and refusing to install would only make you find the original first.
- **Order does not matter.** Install this one first, OMK later (or the other way round). The WebUI checks for OMK every time it opens, so it simply wakes up once OMK is there (and OMK's first start has created its config files, which needs one reboot).
- **Nothing is left half-done.** While OMK is missing, the WebUI is greyed out and every editing tab is locked, so nothing can write a config file that OMK does not own yet.

### OMK installed from here: the WebUI becomes its default, OMK stays untouched

When the installer or the Main tab installs the original for you (*Replace it with the original Oh My Keymint?* / the Install button), this WebUI is also put on OMK's card as its default WebUI (the "linked" choice, see [Notes](notes.md)), unless you chose "separate" earlier. If OMK's folder is not there yet when the install finishes, the link is made at the next boot.

- OMK is downloaded from its own GitHub releases (`qwq233/OhMyKeymint` only), checked to be the original, and installed by your manager **as released**. Nothing inside OMK is modified.
- **OMK keeps updating from qwq233.** Its `module.prop` and its update link are left as they are, so the manager still checks qwq233's repository for new OMK versions. This module's own update link only covers this WebUI.
- What changes on OMK's card is only the `webroot` entry (a link to this WebUI, OMK ships none) and the `description=` line (our status line in front of OMK's own text). Both are put back when you switch the link off on the Main tab, or uninstall this module.


OMK installed in the same session still counts, even before the reboot: the installer also looks at the manager's pending-update folder. The WebUI is then ready right away, but OMK only creates `config.toml` and `injector.toml` on its first start, so every editing tab stays greyed out and locked until you reboot once.

The check only reads `module.prop`, so a fork that copies the original's author and update link cannot be told apart.

## Install

1. Get a zip from a release or GitHub Actions (see [Build and release](build.md)), or run `./build.sh`.
2. Flash the zip in KernelSU (or Magisk with a WebUI host such as WebUI X). It installs hot: the WebUI is available right after the first install, and updates apply live too. The manager keeps its own cached view of the module list, which a script cannot refresh, so after an update it may still show the old version or WebUI: close and reopen the manager, then pull down on the Modules page to refresh. The installer and the WebUI updater both say so.
3. Open the module's WebUI from the module list.

## Languages

The WebUI follows the system language by default: English or Chinese (简体中文). Pick one manually under Settings. English is the fallback.

## Questions during install

The installer reads the volume keys (10 seconds each, counted down on screen from the moment the question is shown; no key press takes the default). `[+]` is Volume UP and `[-]` is Volume DOWN.

- **Another keystore injector is switched on** ([TrickyStore](https://github.com/5ec1cff/TrickyStore), [TrickyStore OSS](https://github.com/beakthoven/TrickyStoreOSS) and [TEESimulator-RS](https://github.com/Enginex0/TEESimulator-RS), which share the id `tricky_store`; [TEESimulator](https://github.com/JingMatrix/TEESimulator), id `teesim`; a copy under another id is recognised by its provider library or an exact name, and an Oh My Keymint copy under another id counts too. The same families Najip/RKP-Mfr-Auto-Match knows. Tricky Addon, WebUIs for OMK and look-alike names such as HMA-OSS are not injectors). Two injectors at once work against each other, so:
  - Original Oh My Keymint **not installed**: *Replace it with the original Oh My Keymint?* Volume UP `[+]` = replace, Volume DOWN `[-]` or no key (10 seconds) = **no**. Replace downloads the latest release from `qwq233/OhMyKeymint` on GitHub (that repository only, checked to be the original), installs it right after this install finishes, and only when that worked switches the other injector **off**. A failed download or install changes nothing. The other module is never removed; switch it on again in your module manager if you want it back. Reboot afterwards.
  - Original **installed and on** and the other one is on too: *Switch the other one off?* Volume UP = switch it off (disabled only), Volume DOWN or no key = leave it. If you switched Oh My Keymint off yourself, nothing is asked: you are running the other one on purpose.
  - Started from the WebUI's update button: never asked, nothing changed.
  - **Tricky Addon** only works with Tricky Store, so when Tricky Store is switched off, Tricky Addon is switched off with it (disabled only, never removed). Switching off TEESimulator (`teesim`) or an Oh My Keymint copy leaves it on. The installer says so before you answer; switch both on again in your module manager to go back.
  The Main tab has the same thing as a **Keystore injector** card (install / replace / switch off, two taps), shown only when there is something to decide.
- **No keystore engine at all** (Oh My Keymint, Tricky Store, TEESimulator, ... none installed, or only switched-off ones, and the original Oh My Keymint is not there): *Install the original Oh My Keymint?* Here the keys are the other way round and the default is to install: Volume DOWN `[-]` or no key (10 seconds) = **install**, Volume UP `[+]` = no. It downloads the latest release the same way as *Replace* above, right after this install finishes; if the download fails nothing is changed. If Oh My Keymint is installed but you switched it off, a fork is installed, or the install was started from the WebUI's update button, nothing is asked.
- **WebUI on the Oh My Keymint card.** Oh My Keymint has no WebUI of its own, so when its card is empty this WebUI is **linked there right away, without a question**. If something else is on the card, or you earlier chose to keep it separate: Volume UP `[+]` = linked (the default WebUI of the OMK card), Volume DOWN `[-]` or no key = separate (only on this module's own card). While linked, this module's own card has no Open button and shows one short line: default WebUI of Oh My Keymint, open it from that card, plus the status; switching the link off brings the Open button back. You can change it later on the Main tab.

## Uninstall

Remove the module in your manager and reboot. `uninstall.sh` first gives the Oh My Keymint card back what it showed before (Tricky Addon's link, a WebUI OMK shipped itself, or nothing) and its own description text, then deletes `/data/adb/omk_control` (backups, keybox library, notes) and any leftover staging folders. OMK's own files in `/data/misc/keystore/omk/` are never touched, so your config and the active keybox stay as they are.
