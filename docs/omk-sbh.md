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

## Reverting on a device

The addon installs the patched `keymint` into OMK's own override slot
(`/data/adb/omk/keymint`), which sits outside the OMK module and survives OMK updates.
Turning Hide StrongBox off deletes that file; OMK then falls back to its own bundled
stock `keymint`. Nothing of qwq233's install is modified.
