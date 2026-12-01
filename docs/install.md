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

## Uninstall

Remove the module in your manager and reboot. `uninstall.sh` then deletes `/data/adb/omk_control` (backups, keybox library, notes) and any leftover staging folders. OMK's own files in `/data/misc/keystore/omk/` are never touched, so your config and the active keybox stay as they are.
