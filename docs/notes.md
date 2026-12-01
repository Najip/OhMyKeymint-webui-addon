# Notes

[README](../README.md) · **English** · [简体中文](zh-CN/notes.md) · [Bahasa Indonesia](id/notes.md)

## Reboots

Nothing in this module needs a reboot to install or use. Config changes apply with the restart buttons (OMK's documented `persist.sys.omk.restart.*` properties, with `/data/adb/omk/restart.*` marker files as fallback). The only case that needs a reboot is switching `vb_key` or `vb_hash` back from `random` to `auto`; the UI shows a Reboot banner after saving that.

## Hot install

`customize.sh` swaps the WebUI into `/data/adb/modules/omk_control` through a staging folder (the old WebUI stays if the swap fails), writes `module.prop` last, then clears the manager's pending-update marker. If the live copy fails it says so and asks for a reboot instead. Same approach as RKP-Mfr-Auto-Match.

## What runs at boot

The module has no native libraries and no mounts. Its only boot script, `service.sh`, waits for the boot to finish and then refreshes the status line in the module description (`status.sh`). It does not touch OMK or its config. `status.sh` only rewrites the `description=` line of this module's own `module.prop`.

## Saving before first start

OMK creates `config.toml` and `injector.toml` itself on its first start and puts generated secrets in them, so this addon never creates them. Until then the editing tabs are greyed out and locked (also while OMK is not installed), and the UI says why. Status and Settings stay usable.

## Tests

Run the helper tests with `./build.sh` (it runs them before zipping) or by hand:

```
node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && node tests/version.test.js
sh tests/omk_check.test.sh && sh tests/uninstall.test.sh && sh tests/status.test.sh
```

CI runs them too. None of this has been tested on every device or OMK version: try it on a spare setup first.
