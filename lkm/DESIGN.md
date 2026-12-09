# Per-app StrongBox hide — design

Goal: make chosen apps (a detector like Duck Detector, or any app the owner
picks) see **no StrongBox** across all four of the detector's cross-checks,
while every other process — GMS / Play Integrity, banking apps, keystore2 —
keeps a **real, working StrongBox and hardware attestation**. The device stays
at Play Integrity **DEVICE**.

## Why "global" broke everything (the lesson)

The earlier approach hid StrongBox globally:
- `killhal` stopped the StrongBox KeyMint HAL for the whole device;
- a bind-mount removed the StrongBox entries from the VINTF manifest at boot.

Both take StrongBox away from *every* process. That collapses the hardware
root-of-trust, so Play Integrity drops to **BASIC**, RCS de-registers, and apps
doing real hardware key-attestation (banking) fail (`CANNOT_ATTEST_IDS`).
Restoring the HAL fixes those but re-exposes StrongBox to the detector. The two
goals are irreconcilable *through a global switch*. The fix is **per-app**: edit
only the chosen app's view; leave the system real.

## The four checks and their per-app mechanism

Duck cross-checks four signals and flags when they **disagree**. To go green,
make all four read "absent" **for the scoped apps only**:

| # | Signal | Per-app mechanism | Where |
|---|--------|-------------------|-------|
| 1 | PackageManager hasSystemFeature(strongbox) | flip the feature name in the scoped app's request to the package service | `sbhide_sbkm.ko` (this branch) / OMK `mask_strongbox_feature` scoped (perapp) |
| 2 | VINTF manifest | drop the two strongbox `.nxp.xml` fragments from the scoped app's `getdents` listing | `sbhide_vintf.ko` / Zygisk `sbhide-vintf-zygisk` (perapp) |
| 3 | ServiceManager isDeclared/getService | flip the strongbox keymint name in the scoped app's servicemanager request → "not found" | `sbhide_sbkm.ko` (this branch) — **the gap perapp did not cover** |
| 4 | keystore2 getSecurityLevel(STRONGBOX) | keystore2/OMK returns HARDWARE_UNAVAILABLE for scoped callers | ks2 companion `sbhide_ks2` (separate module) / OMK get_security_level intercept |

Nothing here touches the HAL, the on-disk manifest, or any global state. Scope
is the app-id list (`uid % 100000`), fed identically to every mechanism.

## Kernel modules (this branch)

- `sbhide_vintf.ko` (v0.2) — `getdents64` kretprobe, check 2. Existing.
- `sbhide_sbkm.ko` (v0.5) — `binder_transaction` kprobe, checks 3 + 1. New.
  Scope is checked first, so only target apps pay any cost; the detector's
  binder-timing honeypot only sees overhead on its own calls.

Both built per GKI KMI by CI (`build-lkm`), bundled with `lkmloader`
(maxsteeel), loaded scoped by `sbhide_lkm.sh load "UIDS"`. `killhal` is removed
from `strongbox.sh`: check 3 is now the scoped `sbkm` LKM.

## Integration with feat/sb-perapp

perapp already carries, per-app and integrity-safe: check 1 (OMK
`mask_strongbox_feature` + aosp-app-scope patches), check 2 (the
`sbhide-vintf-zygisk` module), and `engine.sh` (OMK hot-slot engine running an
omk-plus build only while a feature is on). The one check perapp does **not**
cover is **check 3** — this branch's `sbhide_sbkm.ko` is exactly that.

Integration = perapp + this `.ko`, both scoped to the same app list; check 4 =
ks2 companion (may stay separate — acceptable). If the `sbkm` binder kprobe
ever shows on the Native honeypot, the alternative is a Zygisk hook on
`ServiceManager.isDeclared/getService` in the scoped app's own process (same
model as the perapp VINTF zygisk) — no kernel probe. Decide by the honeypot
ratio.

## WebUI — StrongBox tab: 5 toggles

- **Master** ("Hide StrongBox", auto): ON applies all four checks to the chosen
  apps and **greys out** the four per-check toggles (shown on, driven by the
  master). OFF turns the four into **manual** switches, so one check can be
  hidden or shown on its own — for testing which check a detector reads.
- Per-check toggles: #1 PackageManager, #2 VINTF, #3 ServiceManager,
  #4 Keystore2 — each maps to its mechanism above. The engine/loader applies
  exactly the set that is on, scoped to the selected apps.
- **Owner gate**: the per-app selector lists/affects apps for the owner user
  (user 0, app-ids 10000-19999); the owner picks the apps; nothing is hidden
  from an app that is not selected.

## WebUI — Trust tab: patch-level calendar picker

OMK `[trust]` fields `security_patch`, `os_patchlevel`, `vendor_patchlevel`
are `YYYY-MM-DD`; `boot_patchlevel` is `YYYYMMDD` on many devices. For each,
the field row becomes:

    [ auto ] [ latest ] [ 5th ] [ custom ]      + a calendar

- **auto** → OMK keeps the device's real value.
- **latest** → OMK's newest.
- **5th** → the 5th of the current month (e.g. `2026-12-05`), the common
  Play-Integrity patch convention.
- **custom** → free date; **picking a calendar date auto-selects custom**.

Written as a quoted TOML string in the format each field parses (OMK reads the
value as a `String`, so a bare TOML date type must not be used).

## Performance (follow-up)

The StrongBox tab logic has grown; refactor once the feature set settles:
collapse the per-check status reads into one `strongbox.sh status` call, cache
the app list, and avoid re-rendering the whole tab on each toggle.

## RKP-Mfr-Auto-Match (follow-up, separate repo)

The "waiting for reboot" vs "hot apply" split is incoherent: the Zygisk layer
needs a reboot (it loads at zygote start) while hot-apply only re-reads the
keybox manufacturer for the running keystore path. Rework so the WebUI reports
the two layers separately and asks for a reboot only when the Zygisk part
actually changed; tighten its hand-off with this addon.
