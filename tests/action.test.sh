#!/bin/sh
# Fixture test for action.sh (health check on the module card): a healthy setup passes everything, a broken one
# reports the right failures, and the script ends without waiting (close delay 0 in tests).
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d)
export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg" OMK_TEST_CLOSE_SECS=0 OMK_TEST_STEP=0
M="$T/adb/modules"
mkdir -p "$M/oh_my_keymint" "$M/omk_control/bin" "$T/adb/omk" "$T/cfg" "$T/adb/omk_control"
cp -r module/. "$M/omk_control/"
cp extras/action.sh "$M/omk_control/action.sh"   # kept outside module/: in the zip only when switched on
printf 'id=oh_my_keymint\nversion=v1.0\nauthor=James Clef\nupdateJson=https://raw.githubusercontent.com/qwq233/OhMyKeymint/main/update.json\n' > "$M/oh_my_keymint/module.prop"
echo $$ > "$T/adb/omk/keymint-daemon.pid"   # a live process this user owns (pid 1 cannot be checked without root)
: > "$T/cfg/config.toml"; : > "$T/cfg/injector.toml"
printf '<?xml version="1.0"?>\n<AndroidAttestation><Keybox DeviceID="x"><Key><PrivateKey>-----BEGIN EC PRIVATE KEY-----\nAA\n-----END EC PRIVATE KEY-----</PrivateKey><CertificateChain><Certificate>-----BEGIN CERTIFICATE-----\nAA\n-----END CERTIFICATE-----</Certificate></CertificateChain></Key></Keybox></AndroidAttestation>\n' > "$T/cfg/keybox.xml"
: > "$M/omk_control/bin/dl.jar"; printf '#!/bin/sh\n' > "$T/app_process"; chmod +x "$T/app_process"; export DL_APP="$T/app_process"
OUT=$(sh "$M/omk_control/action.sh" 2>&1)
chk "healthy: no failures" 'echo "$OUT" | grep -q "failed" && echo "$OUT" | grep -q ", 0 failed" && ! echo "$OUT" | grep -q "^❌"'
chk "healthy: OMK installed and running" 'echo "$OUT" | grep -q "^✅ OhMyKeymint v1.0 is installed" && echo "$OUT" | grep -q "^✅ OhMyKeymint is running"'
chk "healthy: keybox and downloader pass" 'echo "$OUT" | grep -q "^✅ TEE keybox" && echo "$OUT" | grep -q "^✅ Built-in downloader"'
chk "StrongBox not set: passed, says it is optional" 'echo "$OUT" | grep -q "^✅ StrongBox keybox not set: optional. Play Integrity only needs the TEE keybox"'
cp "$T/cfg/keybox.xml" "$T/cfg/keybox_strongbox.xml"
SB=$(sh "$M/omk_control/action.sh" 2>&1)
chk "StrongBox set and complete: passed with 💪🏼" 'echo "$SB" | grep -q "^✅ StrongBox keybox is set and looks complete 💪🏼"'
chk "StrongBox set: says detectors may still flag it" 'echo "$SB" | grep -q "Not a promise for detectors"'
rm -f "$T/cfg/keybox_strongbox.xml"
chk "says it closes in 0 seconds here, and ends" 'echo "$OUT" | grep -q "This screen closes in 0 seconds"'
chk "keybox contents are never printed" '! echo "$OUT" | grep -q "BEGIN"'
# linked to the OhMyKeymint card: the WebUI folder is called webui then, and that is fine
mv "$M/omk_control/webroot" "$M/omk_control/webui"
OUT2=$(sh "$M/omk_control/action.sh" 2>&1)
chk "linked (webui folder): module files still complete" 'echo "$OUT2" | grep -q "^✅ Module files are complete"'
mv "$M/omk_control/webui" "$M/omk_control/webroot"
# started as "sh action.sh" from inside the module folder (no path in $0)
OUT3=$(cd "$M/omk_control" && sh action.sh 2>&1)
chk "started without a path: still finds its files" 'echo "$OUT3" | grep -q "^✅ Module files are complete" && echo "$OUT3" | grep -q "^✅ OhMyKeymint is running"'
# broken: another injector on, broken keybox, OMK switched off, no downloader
mkdir -p "$M/tricky_store"; printf 'id=tricky_store\nname=Tricky Store\nversion=v1\n' > "$M/tricky_store/module.prop"
echo "<Keybox>" > "$T/cfg/keybox.xml"; : > "$M/oh_my_keymint/disable"; rm -f "$M/omk_control/bin/dl.jar"
OUT=$(PATH=/usr/bin:/bin sh "$M/omk_control/action.sh" 2>&1)
chk "broken: OMK switched off" 'echo "$OUT" | grep -q "^❌ OhMyKeymint is switched off in the module manager \[HC-02\]"'
chk "broken: incomplete keybox" 'echo "$OUT" | grep -q "^❌ TEE keybox file looks incomplete"'
chk "broken: other injector named" 'echo "$OUT" | grep -q "^❌ Another keystore injector or keybox module is switched on: Tricky Store"'
chk "broken: counts failures" 'echo "$OUT" | grep -qE "[1-9] failed" && echo "$OUT" | grep -q "HC-02: https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-happens-if-i-disable-or-uninstall-omk"'
chk "no OMK at all" 'rm -rf "$M/oh_my_keymint"; sh "$M/omk_control/action.sh" 2>&1 | grep -q "^❌ OhMyKeymint is not installed"'
# the WebUI's Health check button runs healthcheck.sh directly
chk "healthcheck.sh runs alone (WebUI button), no close step" 'O=$(sh "$M/omk_control/healthcheck.sh" 2>&1); echo "$O" | grep -q "^Result: " && ! echo "$O" | grep -q "closes in"'
: > "$T/cancel"
chk "Cancel: stops before the next test" 'O=$(HC_CANCEL="$T/cancel" sh "$M/omk_control/healthcheck.sh" 2>&1); rc=$?; [ $rc = 130 ] && echo "$O" | grep -q "^Cancelled.$" && ! echo "$O" | grep -q "^Result: "'
rm -rf "$T"
exit $fail
