# Notes

[README](../README.md) · **English** · [简体中文](zh-CN/notes.md) · [Bahasa Indonesia](id/notes.md)

## Reboots

Nothing in this module needs a reboot to install or use. Config changes apply with the restart buttons (OMK's documented `persist.sys.omk.restart.*` properties, with `/data/adb/omk/restart.*` marker files as fallback). The only case that needs a reboot is switching `vb_key` or `vb_hash` back from `random` to `auto`; the UI shows a Reboot banner after saving that.

## Hot install

`customize.sh` swaps the WebUI into `/data/adb/modules/omk_control` through a staging folder (the old WebUI stays if the swap fails), writes `module.prop` last, then clears the manager's pending-update marker. If the live copy fails it says so and asks for a reboot instead. Same approach as RKP-Mfr-Auto-Match.

## What runs at boot

The module has no native libraries and no mounts. Its boot script, `service.sh`, does two things. It waits for the boot to finish and refreshes the status line in the module description (`status.sh`, which only rewrites the `description=` line of this module's own `module.prop`). And it starts a small background monitor, `autotarget.sh`, for the **Add new apps automatically** switch (see below). Nothing else runs, and OMK itself is not touched.

## Add new apps automatically

The switch in the Targets tab is **on by default**. While it is on, `autotarget.sh` checks the list of installed apps whenever Android changes `/data/system/packages.list` (it looks at the file's time every 20 seconds, which costs next to nothing) and adds each newly installed app to the `scoop` list in `injector.toml`. OMK reloads that file by itself, so no restart is needed.

- The first run only records which apps are installed. Apps that were already there are never added, and neither are apps you install while the switch is off.
- Skipped: the apps in the bundled exclude list (`exclude.list`, the same list the **Deselect unnecessary** button uses) and Xposed/LSPosed modules.
- It does nothing until OMK has created `injector.toml`, and it stops by itself when the module is disabled or removed.
- Every change first copies the file to `/data/adb/omk_control/backup/injector.toml.auto.<time>` (the newest 20 are kept), and the file is checked before it replaces the old one. If the `scoop` array cannot be read safely, the file is left alone.
- The apps it added are listed in `/data/adb/omk_control/auto_target.log` and shown under the switch. The switch itself is the file `/data/adb/omk_control/auto_target` (`0` = off).
- If you save the target list while the monitor adds something, the save keeps what the monitor added.
- Apps you uninstall stay in the list. Reinstalling an app you had switched off adds it again, because Android treats it as new.

## Saving before first start

OMK creates `config.toml` and `injector.toml` itself on its first start and puts generated secrets in them, so this addon never creates them. Until then the editing tabs are greyed out and locked (also while OMK is not installed), and the UI says why. Status and Settings stay usable.

## Tests

Run the helper tests with `./build.sh` (it runs them before zipping) or by hand:

```
node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && node tests/version.test.js
sh tests/omk_check.test.sh && sh tests/uninstall.test.sh && sh tests/status.test.sh
```

CI runs them too. None of this has been tested on every device or OMK version: try it on a spare setup first.
