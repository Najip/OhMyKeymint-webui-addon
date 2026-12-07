# sbhide (LSPosed)

Per-app StrongBox hide. Scope it to the detector app(s) only; everything else
keeps real StrongBox. Masks Duck Detector's four checks:

1. PackageManager feature flag
2. VINTF (declared instances) — the uncertain one, verify on-device
3. servicemanager registration
4. keystore2 getSecurityLevel — hidden class, tune if it logs "ks2 hook skipped"

## Build

**CI (no local SDK needed):** push to a GitHub repo → Actions → download the
`sbhide-debug-apk` artifact. (Swap `runs-on` to your self-hosted runner later.)

**Local:** open in Android Studio and Run, or with Gradle installed:
`gradle :app:assembleDebug` → `app/build/outputs/apk/debug/`.

## Install & test

1. Install the APK.
2. LSPosed Manager → Modules → enable **SB Hide**.
3. In its **Scope**, tick ONLY the detector app (e.g. Duck). Nothing else.
4. Force-stop the detector, reopen it, run its StrongBox test.
5. Watch the four rows. Checks 1 and 3 should go safe immediately.
   - If **check 2 (VINTF)** still shows: Duck reads the vintf XML as files, not
     via servicemanager — then you need the native `openat` redirect (Zygisk).
   - If **check 4** didn't change and logcat shows "ks2 hook skipped": the
     `KeyStore2.getSecurityLevel` signature differs on your ROM — adjust that hook.

`adb logcat | grep sbhide` shows which hooks landed.
