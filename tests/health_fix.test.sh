#!/bin/sh
# Fixture tests for the Health card side of healthcheck.sh: the @@ROW lines (HC_ROWS=1) and the fixes
# (switch another injector off, keep one Play Integrity provider, switch OMK on, Undo), and what a fix never touches.
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d)
export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg" OMK_TEST_STEP=0
M="$T/adb/modules"; H="$M/omk_control/healthcheck.sh"
mkdir -p "$M/oh_my_keymint" "$M/omk_control" "$T/adb/omk" "$T/cfg" "$T/adb/omk_control"
cp -r module/. "$M/omk_control/"
printf 'id=oh_my_keymint\nversion=v1.0\nauthor=James Clef\nupdateJson=https://raw.githubusercontent.com/qwq233/OhMyKeymint/main/update.json\n' > "$M/oh_my_keymint/module.prop"
echo $$ > "$T/adb/omk/keymint-daemon.pid"; : > "$T/cfg/config.toml"; : > "$T/cfg/injector.toml"
mod() { mkdir -p "$M/$1"; printf 'id=%s\nname=%s\nversion=v1\nversionCode=1\nauthor=%s\n' "$1" "$2" "$3" > "$M/$1/module.prop"; }
mod playintegrityfix "Play Integrity Fix [INJECT]" KOWX712
mod playintegrityfork "Play Integrity Fork" osm0sis
mod tricky_store "Tricky Store" 5ec1cff
ROWS=$(HC_ROWS=1 sh "$H" 2>/dev/null | grep '^@@ROW|')
chk "13 rows" '[ "$(printf "%s\n" "$ROWS" | wc -l)" -eq 13 ]'
chk "no StrongBox keybox: place 5 is the quiet sb.none row" '[ "$(printf "%s\n" "$ROWS" | sed -n 5p | cut -d"|" -f1-4)" = "@@ROW|info|-|sb.none" ]'
chk "injector row: bad, HC-08, tee-off with id=name" 'printf "%s\n" "$ROWS" | grep -q "^@@ROW|bad|HC-08|inj.bad|tee-off|tricky_store=Tricky Store|"'
chk "PIF row: bad, HC-11, pif-pick with both" 'printf "%s\n" "$ROWS" | grep "^@@ROW|bad|HC-11|pif.multi|pif-pick|" | grep -q "playintegrityfix=" '
chk "config row: an empty injector.toml is accepted" 'printf "%s\n" "$ROWS" | grep -q "^@@ROW|ok|-|guard.ok|"'
printf 'version = 1\nscoop = []\n[main]\nenabled = true\nattestation_generation_delay_ms = 0\n' > "$T/cfg/injector.toml"
G12=$(HC_ROWS=1 HC_ONLY=12 sh "$H" 2>/dev/null | grep '^@@ROW|')
chk "config row: a fork leftover -> bad, HC-13, guard-fix naming it" 'printf "%s\n" "$G12" | grep -q "^@@ROW|bad|HC-13|guard.bad|guard-fix|main.attestation_generation_delay_ms|"'
chk "fix guard-fix: removed, then the row passes" 'sh "$H" fix guard-fix | grep -q "^FIX=ok" && ! grep -q delay_ms "$T/cfg/injector.toml" && HC_ROWS=1 HC_ONLY=12 sh "$H" 2>/dev/null | grep -q "|guard.ok|"'
: > "$T/cfg/injector.toml"
chk "rows only with HC_ROWS" '! sh "$H" 2>/dev/null | grep -q "^@@ROW"'
chk "fix: OMK is never switched off" 'sh "$H" fix tee-off oh_my_keymint | grep -q "^FIX=bad id" && [ ! -e "$M/oh_my_keymint/disable" ]'
chk "fix: no paths as ids" 'sh "$H" fix tee-off "../x" | grep -q "^FIX=bad id"'
chk "fix: switch off Tricky Store" 'sh "$H" fix tee-off tricky_store | grep -q "^FIX=ok" && [ -e "$M/tricky_store/disable" ]'
chk "fix: keep one PIF provider" 'sh "$H" fix pif-keep playintegrityfork | grep -q "^FIX=ok" && [ -e "$M/playintegrityfix/disable" ] && [ ! -e "$M/playintegrityfork/disable" ]'
chk "fix: keep must be an enabled provider" 'sh "$H" fix pif-keep oh_my_keymint | grep -q "^FIX=not an enabled provider"'
chk "changes listed" 'grep -qx "off tricky_store" "$T/adb/omk_control/health_changes" && grep -qx "off playintegrityfix" "$T/adb/omk_control/health_changes"'
ROWS=$(HC_ROWS=1 sh "$H" 2>/dev/null | grep '^@@ROW|')
chk "after the fixes: injector and PIF rows pass" 'printf "%s\n" "$ROWS" | grep -q "^@@ROW|ok|-|inj.ok|" && printf "%s\n" "$ROWS" | grep -q "^@@ROW|ok|-|pif.ok|"'
# keybox module: same row and fix as another injector (the WebUI's startup check sends you here)
mod yuri_kb "Yuri Keybox Manager" someone
ROWS=$(HC_ROWS=1 sh "$H" 2>/dev/null | grep '^@@ROW|')
chk "keybox module: injector row bad, tee-off offers it" 'printf "%s\n" "$ROWS" | grep -q "^@@ROW|bad|HC-08|inj.bad|tee-off|yuri_kb=Yuri Keybox Manager|"'
chk "fix: switch the keybox module off" 'sh "$H" fix tee-off yuri_kb | grep -q "^FIX=ok" && [ -e "$M/yuri_kb/disable" ] && grep -qx "off yuri_kb" "$T/adb/omk_control/health_changes"'
ROWS=$(HC_ROWS=1 sh "$H" 2>/dev/null | grep '^@@ROW|')
chk "after that: injector row passes again" 'printf "%s\n" "$ROWS" | grep -q "^@@ROW|ok|-|inj.ok|"'
chk "undo switches them back on" 'sh "$H" fix undo | grep -q "^FIX_COUNT=3" && [ ! -e "$M/tricky_store/disable" ] && [ ! -e "$M/playintegrityfix/disable" ] && [ ! -e "$M/yuri_kb/disable" ]'
rm -rf "$M/yuri_kb"
chk "undo leaves no changes" '[ ! -s "$T/adb/omk_control/health_changes" ]'
: > "$M/oh_my_keymint/disable"
chk "OMK off: row says so with omk-on" 'HC_ROWS=1 sh "$H" 2>/dev/null | grep -q "^@@ROW|bad|HC-02|run.disabled|omk-on|"'
chk "fix: switch OMK on" 'sh "$H" fix omk-on | grep -q "^FIX=ok" && [ ! -e "$M/oh_my_keymint/disable" ] && grep -qx "on oh_my_keymint" "$T/adb/omk_control/health_changes"'
chk "undo never switches OMK off again" 'sh "$H" fix undo >/dev/null; [ ! -e "$M/oh_my_keymint/disable" ]'
chk "RKP missing: recommended with install" 'HC_ROWS=1 sh "$H" 2>/dev/null | grep -q "^@@ROW|info|-|rkp.missing|rkp-install|"'
mkdir -p "$M/rkp_mfr_auto"; printf 'id=rkp_mfr_auto\nversion=v1.0.0\n' > "$M/rkp_mfr_auto/module.prop"
printf '#!/bin/sh\necho ZYGISK_BACKEND=ReZygisk\necho KEYBOX_PATH=/x/keybox.xml\necho IS_RKP=1\necho RKP_MFR=Google\n' > "$M/rkp_mfr_auto/post-fs-data.sh"
chk "RKP installed: its status" 'HC_ROWS=1 sh "$H" 2>/dev/null | grep -q "^@@ROW|ok|-|rkp.match|rkp-ui|Google|"'
printf 'Xiaomi\n' > "$T/adb/rkp_mfr_auto.mfr"
chk "RKP applied another manufacturer: stale, apply fix" 'HC_ROWS=1 sh "$H" 2>/dev/null | grep -q "^@@ROW|warn|-|rkp.stale|rkp-apply|Google|"'
printf '#!/bin/sh\ncase "$1" in --keybox) echo RKP_MFR=Google ;; --hot-apply) echo Google > "%s/adb/rkp_mfr_auto.mfr"; echo "Updated RKP mfr=Google" ;; --status) echo ZYGISK_BACKEND=ReZygisk; echo KEYBOX_PATH=/x; echo IS_RKP=1; echo RKP_MFR=Google ;; esac\n' "$T" > "$M/rkp_mfr_auto/post-fs-data.sh"
chk "rkp-sync applies the new keybox" 'sh "$H" fix rkp-sync | grep -q "^FIX=ok" && [ "$(cat "$T/adb/rkp_mfr_auto.mfr")" = Google ]'
# RKP versions that keep their files in their own folder: the same, read and written there
mkdir -p "$T/adb/rkp_mfr_auto/state"; printf 'Xiaomi\n' > "$T/adb/rkp_mfr_auto/state/mfr"; rm -f "$T/adb/rkp_mfr_auto.mfr"
sed -i "s#/adb/rkp_mfr_auto\.mfr#/adb/rkp_mfr_auto/state/mfr#" "$M/rkp_mfr_auto/post-fs-data.sh"
chk "RKP's own folder: stale, apply fix" 'HC_ROWS=1 sh "$H" 2>/dev/null | grep -q "^@@ROW|warn|-|rkp.stale|rkp-apply|Google|"'
chk "RKP's own folder: rkp-sync applies the new keybox" 'sh "$H" fix rkp-sync | grep -q "^FIX=ok" && [ "$(cat "$T/adb/rkp_mfr_auto/state/mfr")" = Google ]'
rm -rf "$T/adb/rkp_mfr_auto"; sed -i "s#/adb/rkp_mfr_auto/state/mfr#/adb/rkp_mfr_auto.mfr#" "$M/rkp_mfr_auto/post-fs-data.sh"
printf 'Google\n' > "$T/adb/rkp_mfr_auto.mfr"
chk "rkp-sync: applies every time" 'sh "$H" fix rkp-sync | grep -q "^FIX=ok"'
chk "after the apply: match" 'HC_ROWS=1 sh "$H" 2>/dev/null | grep -q "^@@ROW|ok|-|rkp.match|"'
# the keybox's RKP boot state (map[8]): not green and RKP's kernel patch not loaded -> warn with the button to that card
printf '#!/bin/sh\necho ZYGISK_BACKEND=ReZygisk\necho KEYBOX_PATH=/x\necho IS_RKP=1\necho RKP_MFR=Google\necho RKP_VB=orange\n' > "$M/rkp_mfr_auto/post-fs-data.sh"
printf '#!/bin/sh\necho RKPVB_KMI=android14-6.1\necho RKPVB_STATE=off\n' > "$M/rkp_mfr_auto/rkpvb_lkm.sh"
chk "RKP boot state orange, kernel patch off: warn, rkp-vb" 'HC_ROWS=1 HC_ONLY=11 sh "$H" 2>/dev/null | grep -q "^@@ROW|warn|-|rkp.vb|rkp-vb|orange|"'
printf '#!/bin/sh\necho RKPVB_KMI=android14-6.1\necho RKPVB_STATE=loaded\n' > "$M/rkp_mfr_auto/rkpvb_lkm.sh"
chk "RKP boot state orange, kernel patch loaded: ok, matchVb" 'HC_ROWS=1 HC_ONLY=11 sh "$H" 2>/dev/null | grep -q "^@@ROW|ok|-|rkp.matchVb|rkp-ui|Google|"'
printf '#!/bin/sh\necho ZYGISK_BACKEND=ReZygisk\necho KEYBOX_PATH=/x\necho IS_RKP=1\necho RKP_MFR=Google\necho RKP_VB=green\n' > "$M/rkp_mfr_auto/post-fs-data.sh"
printf '#!/bin/sh\necho RKPVB_STATE=off\n' > "$M/rkp_mfr_auto/rkpvb_lkm.sh"
chk "RKP boot state green: the plain match, no kernel patch needed" 'HC_ROWS=1 HC_ONLY=11 sh "$H" 2>/dev/null | grep -q "^@@ROW|ok|-|rkp.match|rkp-ui|Google|"'
rm -f "$M/rkp_mfr_auto/rkpvb_lkm.sh"
printf '#!/bin/sh\necho ZYGISK_BACKEND=ReZygisk\necho KEYBOX_PATH=/x\necho IS_RKP=1\necho RKP_MFR=Google\necho RKP_VB=yellow\n' > "$M/rkp_mfr_auto/post-fs-data.sh"
chk "an RKP without the kernel patch: yellow still warns" 'HC_ROWS=1 HC_ONLY=11 sh "$H" 2>/dev/null | grep -q "^@@ROW|warn|-|rkp.vb|rkp-vb|yellow|"'
: > "$T/adb/rkp_mfr_auto.reboot"
printf '#!/bin/sh\necho ZYGISK_BACKEND=ReZygisk\necho KEYBOX_PATH=/x\necho IS_RKP=1\necho RKP_MFR=Google\necho PENDING_REBOOT=1\n' > "$M/rkp_mfr_auto/post-fs-data.sh"
chk "RKP asks for a reboot itself: pending row" 'HC_ROWS=1 sh "$H" 2>/dev/null | grep -q "^@@ROW|info|-|rkp.pending|reboot|"'
chk "HC_ONLY: just that row" '[ "$(HC_ROWS=1 HC_ONLY=7 sh "$H" 2>/dev/null | grep -c "^@@ROW|")" = 1 ] && HC_ROWS=1 HC_ONLY=7 sh "$H" 2>/dev/null | grep -q "|pif\."'
rm -rf "$M/oh_my_keymint"
chk "OMK missing: still 13 rows (service row says not installed)" '[ "$(HC_ROWS=1 sh "$H" 2>/dev/null | grep -c "^@@ROW|")" = 13 ] && HC_ROWS=1 sh "$H" 2>/dev/null | grep -q "|run.na|"'
# 13. the Play Integrity update guard (pif_guard.sh): the two providers above, no boot script, record or monitor yet
G13=$(HC_ROWS=1 HC_ONLY=13 sh "$H" 2>/dev/null | grep '^@@ROW|')
chk "guard row: not in place -> warn, HC-14, pg-deploy" 'printf "%s\n" "$G13" | grep -q "^@@ROW|warn|HC-14|pg.hook|pg-deploy|"'
chk "guard row: a warning with a code gets its help link in the text output" 'HC_ONLY=13 sh "$H" 2>/dev/null | grep -q "HC-14: https://github.com/Najip/OhMyKeymint-webui-addon/blob/main/docs/troubleshooting.md#hc-14"'
printf 'x\n' > "$T/pkgs.list"; : > "$T/pm.txt"
export OMK_TEST_PKGLIST="$T/pkgs.list" OMK_TEST_PM="$T/pm.txt" OMK_TEST_INTERVAL=1
chk "fix pg-deploy: boot script, record and a monitor that runs the guard" 'sh "$H" fix pg-deploy | grep -q "^FIX=ok" && [ -x "$T/adb/post-fs-data.d/omk_control_pif_guard.sh" ] && [ -f "$T/adb/omk_control/pif_guard.base" ] && [ "$(cat "$T/adb/omk_control/pif_guard.mon")" = "$(cat "$T/adb/omk_control/autotarget.pid")" ]'
chk "guard row: then in place" 'HC_ROWS=1 HC_ONLY=13 sh "$H" 2>/dev/null | grep -q "^@@ROW|ok|-|pg.ok|"'
sh "$M/omk_control/autotarget.sh" stop
unset OMK_TEST_PKGLIST OMK_TEST_PM OMK_TEST_INTERVAL
chk "guard row: monitor stopped -> warn pg.mon" 'HC_ROWS=1 HC_ONLY=13 sh "$H" 2>/dev/null | grep -q "^@@ROW|warn|HC-14|pg.mon|pg-deploy|"'
rm -rf "$M/playintegrityfix" "$M/playintegrityfork"
chk "guard row: no provider -> the quiet pg.none row, nothing said or counted" 'HC_ROWS=1 HC_ONLY=13 sh "$H" 2>/dev/null | grep -q "^@@ROW|info|-|pg.none|" && ! HC_ONLY=13 sh "$H" 2>/dev/null | grep -qi "guard" && HC_ONLY=13 sh "$H" 2>/dev/null | grep -q "0 passed, 0 to check, 0 failed"'
rm -rf "$T"
[ $fail = 0 ] && echo "health fixes ok" || { echo "health fixes FAILED"; exit 1; }
