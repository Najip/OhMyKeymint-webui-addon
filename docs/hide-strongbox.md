# Hide StrongBox — what it does, when it's safe, how to undo it

**Hide StrongBox** makes detector apps (such as Duck Detector) and Play Integrity see a
**TEE-only** device, so the StrongBox check reads consistently instead of showing a mismatch.
It is **off by default**, gated behind confirmations, and **fully reversible**.

## What it changes

Detectors cross-reference four independent signals; all four must agree. This feature drives all
four from the addon:

1. **PackageManager feature** — a module overlay serves a copy of the StrongBox permission file with
   the `android.hardware.strongbox_keystore` flag removed.
2. **VINTF manifest** — the overlay blanks the StrongBox-only VINTF fragment so the manifest no
   longer declares it.
3. **ServiceManager** — the StrongBox KeyMint HAL is stopped **after boot completes**, so it leaves
   servicemanager. The init service is **not** disabled; it starts normally at every boot.
4. **keystore2** — OhMyKeymint is told (via its `mask_strongbox_feature` config) to report StrongBox
   as unavailable, so `getSecurityLevel(STRONGBOX)` returns "hardware type unavailable". This needs
   a patched (omk-sbh) OhMyKeymint build.

Nothing is written to `/vendor`. The real files stay; the overlay only shadows them. One reboot
applies everything — there is no live keystore2 restart, so biometric/auth state stays clean.

## When it is safe — and when it is not

**It is safe** on devices where file encryption (FBE) and credential keys are **TEE-backed**. This
is the normal case on most HyperOS/Xiaomi devices. Stopping the StrongBox HAL after boot has no
effect on decryption there, because decryption already happened at boot with the HAL alive, and the
HAL starts again at the next boot.

**It is NOT safe** on devices where **StrongBox backs the file-encryption or credential keys** (seen
on some StrongBox implementations, e.g. certain Thales units). On those devices, stopping the
StrongBox HAL can prevent data from decrypting until the next reboot. If your device is one of
these, **do not use the "Stop HAL" check** (leave that sub-toggle off in Advanced); the StrongBox
service check will then still show, but the other parts still help.

## Which apps might be affected

Most apps check the StrongBox feature flag first (now off) and simply use TEE, so **new** keys are
fine. The real risk is apps that **already created a StrongBox-level key** before hiding — those
keys cannot be used while StrongBox is hidden. Candidates:

- Contactless payment (Google Wallet / tap-to-pay cards) provisioned at StrongBox level.
- NFC digital keys (transit, access, car, hotel) in wallet apps.
- Passkeys / FIDO2 credentials created StrongBox-backed.
- A small number of banking / enterprise apps that pin StrongBox key attestation.

In many regions few or none of these require StrongBox. If one does, it typically falls back to TEE,
or needs to be set up again.

## It is reversible

Turn **Hide StrongBox off** and **reboot**. The overlay is removed, the HAL runs normally, OhMyKeymint
reports StrongBox again, and any key that was StrongBox-bound works again. Nothing of the original
OhMyKeymint install is modified, and your config and keyboxes are untouched. KernelSU safe mode plus
a reboot also neutralizes it.

## If your device has no StrongBox

There is nothing to hide — keep the original OhMyKeymint. The feature greys itself out in that case.
