# Keybox

[README](../README.md) · **English** · [简体中文](zh-CN/keybox.md)

OMK reads `/data/misc/keystore/omk/keybox.xml` (TEE) and optionally `/data/misc/keystore/omk/keybox_strongbox.xml` (StrongBox, added upstream in qwq233/OhMyKeymint@24f0c8c "allow to set separate strongbox keybox"). Without the StrongBox file, StrongBox follows the TEE keybox. OMK watches both files and reloads on change.

## Library

Keyboxes are first saved to a library in `/data/adb/omk_control/keyboxes/`, then applied. This is the same idea as TEESimulator: pick from a list instead of typing into a field.

- **Every import replaces the TEE keybox right away** (file, link, saved source, repository page, AOSP, pasted text): the keybox is saved to the library and applied in one step. One that is expired, incomplete or unreadable is only saved, with a message saying why; the **Use for TEE** button can still apply it.
- The **Import:** buttons are stacked top to bottom, each with an icon: **From Repo** (with the word *Recommended* beside it), **From File** and **From AOSP**. Below them: saved sources, a link, and pasted text.
- **From File** opens the addon's own file picker, not Android's. Android's picker goes by the type the phone stored for a file, so a `keybox.xml` saved by Telegram or a browser as a generic file is greyed out there. Ours lists the shared storage itself (what a file manager shows without root, nothing else):
  - It opens in the folder you used last, the first time in **Download**. Buttons at the top jump to Download, Documents, Telegram and WhatsApp when those folders exist.
  - It shows folders and `.xml` files; a file that really holds a keybox has a **keybox** mark, a file changed in the last day a **new** mark. **All files** also shows files without `.xml` and hidden files.
  - Sort by date, name or size, in either direction, and search by name in the folder.
  - **Find keyboxes** searches Download, Documents, Telegram and WhatsApp (three folders deep) and lists the keyboxes it finds.
  - Tap a file, then **Import**. A file that is not a keybox is refused and nothing is stored. **System picker** opens Android's picker instead.
- Sources: AOSP (bundled), the public keybox repository ([keybox.kowx712.cc](https://keybox.kowx712.cc), opened inside the app), your own https sources, a local file, or pasted text.
- **Sources** (like Tricky Addon's custom source): a source is a link that returns a keybox (plain XML, base64 or hex). **Addon link** is built in; **+ Add source** saves your own (a name and an https link, up to 20, kept in `/data/adb/omk_control/keybox_sources.json`). Tap a source to import its keybox; the pencil edits or deletes it. For a one-off link, use the **From a link** box.
- The same name replaces the older copy, and a keybox that is already in the library under another name is not stored twice.
- Each entry can be applied (**Use for TEE**), inspected, renamed or deleted. The one in use is marked.
- The **In use** card shows OMK's two file paths (read from the phone, not typed in), whether each holds a keybox from the library, and for an unknown one a **Save to library** button.
- The library is a collapsed dropdown ("Saved keyboxes (n of limit)") so it does not take over the tab.

## StrongBox

Optional, with its own library and its own import: **From File** and a link only. The repository page and the AOSP test key give TEE keyboxes, so they are not offered here. An import there replaces the StrongBox keybox only; the TEE keybox is not touched. **Remove (follow TEE)** deletes the StrongBox keybox so StrongBox follows TEE again.

What it is for: Play Integrity, strong verdict included, only needs the TEE keybox (Google describes the strong verdict as hardware-backed signals plus a recent security patch; it does not mention StrongBox). StrongBox is a separate security chip some phones have, and a few apps (some banking, wallet or passkey apps) ask for a StrongBox-backed key by name. This keybox answers those requests; without one, OMK uses the TEE keybox, which most apps accept. **A StrongBox keybox is no promise for detectors.** Detectors such as Duck Detector also compare StrongBox answers with what the phone itself declares. OMK cannot add StrongBox to a phone that lacks it. Duck Detector (since eltavine/Duck-Detector-Refactoring commits cd5ffb3e and 2392f7ae, late November 2026) also asks a StrongBox-advertising phone for a StrongBox attestation key and fails it when no intermediate certificate subject in the chain contains StrongBox. A regular TEE keybox cannot satisfy that check, and adding a keybox to this section does not fix it unless the keybox's own chain really is a StrongBox one. OMK loads whatever valid file you give it and does not check this. On a phone that has StrongBox, a notice right above this section says so: red until you tick **I understand.** and press **Dismiss**, then a yellow reminder. The tick must be ticked (again each time you open the tab) before this section's file picker and link import can be used; until then they stay greyed out, and tapping them shows a reminder to tick it. This is from reading the Duck Detector code, not from testing every phone.

## Validity and days left

Every keybox, the one in use and each saved one, shows until when it is valid and how many days are left. The date is the earliest end date of all certificates in it, in your phone's time zone. The colour tells how near the end is, on two scales, because the two kinds of keybox live very differently:

| Keybox | Yellow | Red |
|---|---|---|
| Factory keybox (lasts years) | 30 days left or fewer | 15 days left or fewer |
| RKP keybox (lasts days or weeks, marked **RKP**) | fewer than 5 days left | fewer than 2 days left |

The same line for the keybox in use (and for the StrongBox keybox when it has its own) is on the status card of the **Main** tab, so you see it without opening this tab.

On its last two days the text changes to **Expires tomorrow** and **Expires today**, always in red. For the keybox in use a warning line is added then, and again once it has expired, as apps that check the keybox stop passing from that moment. A keybox counts as RKP when one of its certificates carries the Remote Key Provisioning extension (`1.3.6.1.4.1.11129.2.1.30`).

## Automatic clean-up

Inside each library dropdown:

- **Clean up automatically** (on by default) removes keyboxes that have not been used for more than 30 days, then the oldest ones beyond the limit. "Used" means applied; the age counts from when a keybox was last applied or replaced (or saved, if never applied).
- **Remove expired keyboxes** (its own switch, on by default) removes a saved keybox 2 days after it expired, your own imported ones too. Before it goes, its entry says so: "Expired and not in use: will be removed in 2 days". The keybox in use is never removed and shows no countdown. The days only count while a keybox is unused: they run from the day it expired, or from the day it was last in use when that is later, and start over when it is used again. With the phone's clock unset (a date before 2023) nothing is removed for being expired.
- **Keep at most** (default 5, 1 to 50, a number box with up and down arrows) is counted for the TEE library and the StrongBox library separately.
- The keybox in use and the one you just added are never removed. A file whose date looks wrong (clock not set) is not removed for age.
- It runs when the Keybox tab is opened, not in the background. The settings are in `/data/adb/omk_control/keybox_settings.json`.
- The file is copied as it is. Which entry is in use is found by comparing hashes, so it still works if you replaced the file by hand.
- Invalid files are rejected before they are saved.

## Inspect

Shows the Device ID, the keys and their algorithms, certificate count, whether a private key is present, and the serial with its expiry date, so you can see an expired keybox before applying it. Private key content is never shown.

## Risks

- The AOSP key is the public software test key (not a Google hardware chain) and the bundled one is expired (its EC leaf certificate ended on 2026-01-08). It is there as a format sample and for testing, not as a working key.
- Keyboxes from public repositories are shared by many people and can be revoked at any time.
- Oh My Keymint's default (`retire_stale_keybox_bound_keys` on) deletes keys attested under the old identity when the effective keybox changes, so apps ask for login again. This addon switches that setting off once for each Oh My Keymint install, see [Notes](notes.md#keeping-app-logins-across-a-keybox-change). The setting is the last card of the Settings tab (**App logins when the keybox changes**, folded, behind a tick); this tab shows a warning only while it is on.
- Replacing is atomic (temp file in the same folder, then one rename) and the old file is backed up first. Backups contain private keys, so the backup folder is mode 700.
