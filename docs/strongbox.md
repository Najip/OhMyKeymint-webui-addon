# Hide StrongBox

[README](../README.md) · **English** · [简体中文](zh-CN/strongbox.md)

Optional, and off unless you switch it on. It makes the phone look as if it has no StrongBox, only the TEE. It changes what detector apps show. **Play Integrity does not need it.**

The **StrongBox** tab is one of the extra tabs: switch on **Settings > Advanced mode** to see it (the **More…** button at the end of the tab bar leads there).

## What it changes

An app can ask about StrongBox in four places, and all four have to give the same answer:

| Check on the tab | What it is |
| --- | --- |
| 1. PackageManager feature | The StrongBox feature flag of the phone |
| 2. VINTF manifest | The StrongBox entry in the vendor manifest |
| 3. ServiceManager | The StrongBox hardware service |
| 4. keystore2 level | What the keystore answers when an app asks for a StrongBox level |

Checks 1 to 3 are covered by a small extra module that this addon installs through your root manager. Check 4 needs a patched build of Oh My Keymint called **omk-sbh**, see [omk-sbh](omk-sbh.md).

## What can stop working

Apps that keep their keys in the real StrongBox (some banking, wallet and passkey apps) cannot reach those keys while this is on. They can stop working, or ask you to sign in or set them up again. Nothing here deletes those keys, but an app may throw them away by itself once it cannot reach them.

## Before you switch it on

- **Health has to be clean.** The first time, the switch stays locked while Health still has something to fix (**Fix Health first**). Hiding StrongBox on a setup that does not work yet only adds problems.
- **Oh My Keymint must have started once**, so that its `config.toml` exists. If it does not, nothing is changed and a message says so: reboot once, then try again.
- **You need an omk-sbh build that matches your Oh My Keymint version.** This repository does not publish one. **Install patched OMK (omk-sbh)** looks for it in the releases of the repository your addon build came from: a fork that runs the omk-sbh workflow has it, the original repository does not. Without one the button says there is no build to download, and you flash one you built or were given with your module manager.

## Switching it on

1. Open the **StrongBox** tab and tap the **Hide StrongBox** switch.
2. A notice opens. Scroll it to the end: only then can you tick **I have read this and accept the risk**. Then solve the sum (**Another sum** gives a different one) and press **Continue**. This is asked once.
3. The addon installs the extra module, keeps a copy of your `config.toml` in `/data/adb/omk_control/omk-config.bak`, and sets the option in it. Your seeds, keyboxes and app list are not changed.
4. Install omk-sbh if it is not installed yet, **before** the reboot.
5. Reboot. All four checks change together at boot, never one by one.

## Reading the Checks card

**Absent** or **Hidden** is good. **Present** means that part still shows StrongBox.

The line under it tells whether omk-sbh is the build that is running:

| It says | Meaning |
| --- | --- |
| detected | The patched build is running and check 4 is hidden |
| mask not applied yet | The option is set but the keystore still gives out StrongBox: reboot, or the original Oh My Keymint is installed |
| not confirmed | Could not tell |

## Half hidden

If only some of the four apply, detector apps see the mismatch, and integrity can break until it is fixed. That is worse than not hiding at all. The usual reasons: the original Oh My Keymint is running instead of omk-sbh, the extra module was switched off or removed in the module manager, or the reboot has not happened.

You are told in three places:

- **StrongBox tab**: a note with **Clear it**, which removes what is there so you can start again. Switching **Hide StrongBox** on finishes it instead.
- **Health tab**: a row with a button that opens the StrongBox tab, see [HC-14](troubleshooting.md#hc-14) and [HC-15](troubleshooting.md#hc-15).
- **Module manager**: this addon's card shows **⚠️ StrongBox half hidden: omk-sbh is not running**.

## Updates of Oh My Keymint

While Hide StrongBox is on:

- An Oh My Keymint update is **kept on hold** until an omk-sbh build of that version exists. The Main tab says so instead of offering the update. When the matching build is there, the prompt offers **omk-sbh** instead of the original.
- **Do not update Oh My Keymint from the module manager.** That installs the original build, and after the reboot StrongBox shows again, half hidden.
- If an original build is already waiting for the reboot, the StrongBox tab, the Health tab and this addon's card in the module manager (**⚠️ stock OMK update waiting: StrongBox would show again**) warn about it. Flash the matching omk-sbh before you reboot, or switch Hide StrongBox off first.
- With a build from the original repository there is no omk-sbh to wait for, so the hold stays until you flash a matching omk-sbh yourself or switch Hide StrongBox off.

## Advanced card

Three separate switches (**HAL stop**, **keystore2 mask**, **OMK re-detect**) for finding out which part fails on a phone. Leave them as they are unless you are asked to change one: switching a single part by hand is how a phone ends up half hidden.

## Diagnostic

**Save diagnostic** writes a full StrongBox report to `/sdcard/Download/strongbox_probe_<model>.txt`. Attach that file when you report a problem.

## Switching it off

Switch **Hide StrongBox** off and reboot. Uninstalling this addon does the same. Your Oh My Keymint settings and keyboxes are not touched either way.

The omk-sbh build stays installed. With the option off it behaves like the original; to go back to the original build, flash the original Oh My Keymint zip with your module manager.

## No promise

This is not a promise that any detector or app will pass, now or after its next update. It can stop working at any time.
