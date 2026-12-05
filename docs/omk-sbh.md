# omk-sbh — patched OhMyKeymint build (StrongBox mask)

`omk-sbh` is a build of **OhMyKeymint by qwq233 (James Clef)** with one small, documented
change added, used by this addon's optional **Hide StrongBox** feature. It is a derivative
work, **not** the original, and is **not affiliated with or endorsed by** qwq233.

## What it is based on

- Upstream: <https://github.com/qwq233/OhMyKeymint>
- Pinned commit: the `external/OhMyKeymint` submodule (currently `7742865`, tag `1.3.0-7742865`)
- The complete source needed to reproduce the binary is this repository: the submodule pin +
  `patches/mask_strongbox_feature.patch` + the build workflow `.github/workflows/omk-sbh-build.yml`.

## The change (the whole of it)

A config flag `mask_strongbox_feature` (off by default). When set, OMK reports its StrongBox
KeyMint as **absent** without running detection, so `keystore2 getSecurityLevel(STRONGBOX)`
returns `HARDWARE_TYPE_UNAVAILABLE` and only TEE is offered. This covers Duck Detector's
keystore2 StrongBox check; the module's overlay + HAL stop cover the other three checks.

- `src/config.rs` — adds the `mask_strongbox_feature: bool` field to `MainConfig` (default `false`).
- `src/plat/keymint_profile.rs` — `strongbox_keymint_present()` returns `false` when the flag is set.

The full diff is in [`patches/mask_strongbox_feature.patch`](../patches/mask_strongbox_feature.patch).
Nothing else is modified. The same approach exists in the ITxiao6666 OMK fork; this ports only
that flag onto qwq233's base.

## License

OhMyKeymint is distributed under qwq233's own license (`LICENSE.md` — a General License
Agreement — and `LICENSE-2`), **not** this addon's GPL-3.0. Those license files are kept inside
every built `omk-sbh` artifact. This derivative:

- is distributed **non-commercially** (free), under the same license terms;
- keeps qwq233's copyright, attribution and license files intact;
- is named `omk-sbh`, not "OhMyKeymint", and does not imply qwq233's endorsement.

## Installing and reverting on a device

`omk-sbh` is a complete Oh My Keymint module zip: the same module id, name and version as the
original it was built from, plus a marker file named `omk-sbh`. It replaces the installed
Oh My Keymint the way an update does. Your `config.toml`, keyboxes and app list are kept outside
the module; the addon also keeps a copy of `config.toml` before the swap.

The flag is off by default, so until Hide StrongBox is switched on the build behaves like the
original. To go back to the original build, switch Hide StrongBox off and flash the original
Oh My Keymint zip with your module manager.

This repository does not publish `omk-sbh` builds. The build workflow runs on forks only.

How to use the feature: [Hide StrongBox](strongbox.md).
