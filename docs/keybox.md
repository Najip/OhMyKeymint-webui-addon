# Keybox

[README](../README.md) · **English** · [简体中文](zh-CN/keybox.md) · [Bahasa Indonesia](id/keybox.md)

OMK reads `/data/misc/keystore/omk/keybox.xml` (TEE) and optionally `/data/misc/keystore/omk/keybox_strongbox.xml` (StrongBox, added upstream in qwq233/OhMyKeymint@24f0c8c "allow to set separate strongbox keybox"). Without the StrongBox file, StrongBox follows the TEE keybox. OMK watches both files and reloads on change.

## Library

Keyboxes are first saved to a library in `/data/adb/omk_control/keyboxes/`, then applied. This is the same idea as TEESimulator: pick from a list instead of typing into a field.

- **Add** from: AOSP (bundled), the public keybox repository ([keybox.kowx712.cc](https://keybox.kowx712.cc), opened inside the app), your own https sources, a local file, or pasted text.
- **Sources** (like Tricky Addon's custom source): a source is a link that returns a keybox (plain XML, base64 or hex). **Addon link** is built in; **+ Add source** saves your own (a name and an https link, up to 20, kept in `/data/adb/omk_control/keybox_sources.json`). Tap a source to add its keybox to the library; the pencil edits or deletes it. For a one-off link, use the **From a link** box.
- Each entry can be applied to **TEE**, **StrongBox** or **both**, inspected, renamed or deleted. Entries that are in use are marked.
- Removing the StrongBox keybox makes it follow TEE again.
- The **In use** card shows OMK's two file paths (read from the phone, not typed in), whether each holds a keybox from the library, and for an unknown one a **Save to library** button.
- **Import straight to StrongBox**: a file or an https link, kept short on purpose (no repository page, AOSP or paste there). The keybox is saved to the library and applied to StrongBox only, TEE is not changed.
- The file is copied as it is. Which entry is in use is found by comparing hashes, so it still works if you replaced the file by hand.
- Invalid files are rejected before they are saved.

## Inspect

Shows the Device ID, the keys and their algorithms, certificate count, whether a private key is present, and the serial with its expiry date, so you can see an expired keybox before applying it. Private key content is never shown.

## Risks

- The AOSP key is the public software test key (not a Google hardware chain) and the bundled one is expired (its EC leaf certificate ended on 2026-01-08). It is there as a format sample and for testing, not as a working key.
- Keyboxes from public repositories are shared by many people and can be revoked at any time.
- With `retire_stale_keybox_bound_keys` on (OMK default), changing the effective keybox deletes keys attested under the old identity, so apps may need to re-register. The Keybox tab shows the current setting.
- Replacing is atomic (temp file in the same folder, then one rename) and the old file is backed up first. Backups contain private keys, so the backup folder is mode 700.
