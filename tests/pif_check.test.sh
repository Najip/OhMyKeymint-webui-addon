#!/bin/sh
# Fixture test for module/pif_check.sh (Play Integrity provider + Zygisk detection, restart-needed logic).
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
new() { T=$(mktemp -d); export OMK_TEST_ADB="$T/adb"; export OMK_TEST_BOOTID_FILE="$T/bootid"; echo boot-1 > "$T/bootid"; mkdir -p "$T/adb/modules" "$T/adb/modules_update" "$T/adb/omk_control"; }
mod() { # dir id name version vcode author updateJson   (a module is more than its module.prop: a script beside it)
  mkdir -p "$1/$2"; printf 'id=%s\nname=%s\nversion=%s\nversionCode=%s\nauthor=%s\nupdateJson=%s\n' "$2" "$3" "$4" "$5" "$6" "$7" > "$1/$2/module.prop"; : > "$1/$2/service.sh"; }
out() { sh module/pif_check.sh; }
get() { out | sed -n "s/^$1=//p"; }
inject() { mod "$T/adb/modules" playintegrityfix "Play Integrity Fix [INJECT]" "v4.5-inject-s" 45 "KOWX712" "https://raw.githubusercontent.com/KOWX712/PlayIntegrityFix/inject/update.json"; }

new; chk "no module -> missing" '[ "$(get PIF_STATUS)" = missing ]'
chk "no zygisk -> missing" '[ "$(get ZYGISK_STATE)" = missing ]'

new; inject
chk "inject variant detected" '[ "$(get PIF_VARIANT)" = inject ]'
chk "enabled, no snapshot -> active" '[ "$(get PIF_STATUS)" = active ]'
chk "name and version reported" '[ "$(get PIF_NAME)" = "Play Integrity Fix [INJECT]" ] && [ "$(get PIF_VERSION)" = "v4.5-inject-s" ]'

new; mod "$T/adb/modules" playintegrityfix "Play Integrity Fork" "v19" 19000 "osm0sis" "https://raw.githubusercontent.com/osm0sis/PlayIntegrityFork/main/update.json"
chk "fork variant detected" '[ "$(get PIF_VARIANT)" = fork ]'

new; mod "$T/adb/modules" playintegrityfix "Play Integrity Fix" "v19.2" 19200 "KOWX712" "https://raw.githubusercontent.com/KOWX712/PlayIntegrityFix/main/update.json"
chk "non-inject KOWX712 variant detected" '[ "$(get PIF_VARIANT)" = main ]'

new; inject; touch "$T/adb/modules/playintegrityfix/disable"
chk "disabled, no snapshot -> inactive" '[ "$(get PIF_STATUS)" = inactive ] && [ "$(get PIF_REASON)" = disabled ]'

# enabled after boot -> restart needed
new; inject; touch "$T/adb/modules/playintegrityfix/disable"; sh module/pif_check.sh snapshot
rm -f "$T/adb/modules/playintegrityfix/disable"
chk "enabled after boot -> restart (enabled)" '[ "$(get PIF_STATUS)" = restart ] && [ "$(get PIF_REASON)" = enabled ]'

# disabled after boot -> restart needed
new; inject; sh module/pif_check.sh snapshot; touch "$T/adb/modules/playintegrityfix/disable"
chk "disabled after boot -> restart (disabled)" '[ "$(get PIF_STATUS)" = restart ] && [ "$(get PIF_REASON)" = disabled ]'

# unchanged since boot -> active
new; inject; sh module/pif_check.sh snapshot
chk "unchanged since boot -> active" '[ "$(get PIF_STATUS)" = active ]'

# updated in place (version code changed since boot)
new; inject; sh module/pif_check.sh snapshot; mod "$T/adb/modules" playintegrityfix "Play Integrity Fix [INJECT]" "v4.6-inject-s" 46 KOWX712 ""
chk "version changed since boot -> restart (updated)" '[ "$(get PIF_STATUS)" = restart ] && [ "$(get PIF_REASON)" = updated ]'

# staged update from the manager
new; inject; sh module/pif_check.sh snapshot; mod "$T/adb/modules_update" playintegrityfix "Play Integrity Fix [INJECT]" "v4.6-inject-s" 46 KOWX712 ""
chk "pending update -> restart (updated), shows the new version" '[ "$(get PIF_STATUS)" = restart ] && [ "$(get PIF_REASON)" = updated ] && [ "$(get PIF_VERSION)" = "v4.6-inject-s" ]'

# first install after boot
new; sh module/pif_check.sh snapshot; inject
chk "installed after boot -> restart (installed)" '[ "$(get PIF_STATUS)" = restart ] && [ "$(get PIF_REASON)" = installed ]'
new; mod "$T/adb/modules_update" playintegrityfix "Play Integrity Fix [INJECT]" "v4.5-inject-s" 45 KOWX712 ""
chk "staged first install -> restart (installed)" '[ "$(get PIF_STATUS)" = restart ] && [ "$(get PIF_REASON)" = installed ]'

# scheduled for removal
new; inject; sh module/pif_check.sh snapshot; touch "$T/adb/modules/playintegrityfix/remove"
chk "marked for removal -> restart (removed)" '[ "$(get PIF_STATUS)" = restart ] && [ "$(get PIF_REASON)" = removed ]'

# a snapshot from an earlier boot is ignored
new; inject; touch "$T/adb/modules/playintegrityfix/disable"; sh module/pif_check.sh snapshot; rm -f "$T/adb/modules/playintegrityfix/disable"; echo boot-2 > "$T/bootid"
chk "snapshot from an earlier boot is ignored" '[ "$(get PIF_STATUS)" = active ]'

# snapshot ifnew keeps this boot's snapshot
new; inject; touch "$T/adb/modules/playintegrityfix/disable"; sh module/pif_check.sh snapshot; rm -f "$T/adb/modules/playintegrityfix/disable"
sh module/pif_check.sh snapshot ifnew
chk "snapshot ifnew does not overwrite this boot's snapshot" '[ "$(get PIF_STATUS)" = restart ]'
echo boot-2 > "$T/bootid"; sh module/pif_check.sh snapshot ifnew
chk "snapshot ifnew writes after a new boot" '[ "$(sed -n "s/^#boot=//p" "$T/adb/omk_control/boot_modules.txt")" = boot-2 ]'

# two enabled providers conflict
new; inject; mod "$T/adb/modules" pif_extra "Play Integrity Fix Extra" "1" 1 someone ""
chk "two enabled providers are reported" '[ -n "$(get PIF_CONFLICT)" ] && get PIF_CONFLICT | grep -q playintegrityfix && get PIF_CONFLICT | grep -q pif_extra'
new; inject; mod "$T/adb/modules" pif_extra "Play Integrity Fix Extra" "1" 1 someone ""; touch "$T/adb/modules/pif_extra/disable"
chk "one enabled and one disabled is no conflict" '[ -z "$(get PIF_CONFLICT)" ] && [ "$(get PIF_ID)" = playintegrityfix ]'

# several installed: the enabled one is detected, each is listed
new; mod "$T/adb/modules" playintegrityfix "Play Integrity Fork" "v19" 19000 "osm0sis" "https://raw.githubusercontent.com/osm0sis/PlayIntegrityFork/main/update.json"
mod "$T/adb/modules" pif_kow "Play Integrity Fix [INJECT]" "v4.5-inject-s" 45 KOWX712 ""
touch "$T/adb/modules/playintegrityfix/disable"
chk "two installed are both listed" '[ "$(out | grep -c "^PIF_MOD=")" = 2 ]'
chk "the enabled one is the summary" '[ "$(get PIF_ID)" = pif_kow ] && [ "$(get PIF_VARIANT)" = inject ] && [ "$(get PIF_STATUS)" = active ]'
chk "list marks which is enabled" 'out | grep -q "^PIF_MOD=pif_kow|Play Integrity Fix \[INJECT\]|v4.5-inject-s|inject|1|active|" && out | grep -q "^PIF_MOD=playintegrityfix|Play Integrity Fork|v19|fork|0|inactive|disabled"'
chk "no conflict while only one is on" '[ -z "$(get PIF_CONFLICT)" ]'
rm -f "$T/adb/modules/playintegrityfix/disable"
chk "both on is a conflict" '[ -n "$(get PIF_CONFLICT)" ]'
new; mod "$T/adb/modules" playintegrityfix "Play Integrity Fork" "v19" 19000 "osm0sis" ""; touch "$T/adb/modules/playintegrityfix/disable"
mod "$T/adb/modules" pif_kow "Play Integrity Fix [INJECT]" "v4.5-inject-s" 45 KOWX712 ""; touch "$T/adb/modules/pif_kow/disable"
chk "all disabled: still listed, summary inactive" '[ "$(out | grep -c "^PIF_MOD=")" = 2 ] && [ "$(get PIF_STATUS)" = inactive ]'

# zygisk
new; mod "$T/adb/modules" zygisksu "Zygisk Next" "1.2" 1200 Dr-TSNG ""; mod "$T/adb/modules" zygisk_lsposed "Zygisk - LSPosed" "1" 1 x ""
chk "Zygisk module found, LSPosed not mistaken for it" '[ "$(get ZYGISK_STATE)" = found ] && [ "$(get ZYGISK_NAME)" = "Zygisk Next" ] && [ "$(get ZYGISK_ENABLED)" = 1 ]'
touch "$T/adb/modules/zygisksu/disable"
chk "disabled Zygisk reported (installed, off)" '[ "$(get ZYGISK_STATE)" = found ] && [ "$(get ZYGISK_ENABLED)" = 0 ] && [ "$(get ZYGISK_NAME)" = "Zygisk Next" ]'

# a module that only USES Zygisk (ships a zygisk/ folder, like HMA-OSS Zygisk) is not the backend
new; mod "$T/adb/modules" hma_oss "HMA-OSS Zygisk" "1" 1 x ""; mkdir -p "$T/adb/modules/hma_oss/zygisk"; : > "$T/adb/modules/hma_oss/zygisk/arm64-v8a.so"
chk "HMA-OSS Zygisk is not taken for the backend" '[ "$(get ZYGISK_STATE)" = missing ] && [ -z "$(get ZYGISK_NAME)" ]'
# the real one next to it wins
new; mod "$T/adb/modules" hma_oss "HMA-OSS Zygisk" "1" 1 x ""; mkdir -p "$T/adb/modules/hma_oss/zygisk"
mod "$T/adb/modules" rezygisk "ReZygisk" "1" 1 PerformanC ""
chk "ReZygisk found next to HMA-OSS" '[ "$(get ZYGISK_NAME)" = ReZygisk ] && [ "$(get ZYGISK_ENABLED)" = 1 ]'
# an unknown provider is found by its library
new; mod "$T/adb/modules" some_provider "Some Provider" "1" 1 x ""; mkdir -p "$T/adb/modules/some_provider/lib64"; : > "$T/adb/modules/some_provider/lib64/libzygisk.so"
chk "unknown provider found by its libzygisk.so" '[ "$(get ZYGISK_NAME)" = "Some Provider" ]'
# built-in FolkZygisk (FinaSU)
new; mkdir -p "$T/adb/ksu"; echo '{"enabled": true}' > "$T/adb/ksu/zygisk.json"
chk "built-in FolkZygisk found" '[ "$(get ZYGISK_NAME)" = "FolkZygisk (built-in)" ]'
# name fallback, but never LSPosed / Shamiko
new; mod "$T/adb/modules" fancy_zygisk "Fancy Zygisk Loader" "1" 1 x ""; mod "$T/adb/modules" shamiko "Shamiko" "1" 1 x ""
chk "name fallback finds a future provider" '[ "$(get ZYGISK_NAME)" = "Fancy Zygisk Loader" ]'
new; mod "$T/adb/modules" zygisk_lsposed "Zygisk - LSPosed" "1" 1 x ""
chk "LSPosed alone is not a backend" '[ "$(get ZYGISK_STATE)" = missing ]'

# two providers: the second installed switched off next to the running one
fork2() { mod "$1" playintegrityfork "Play Integrity Fork" "v20-Canary" 26121200 osm0sis "https://github.com/Najip-dev/PlayIntegrityFork/releases/download/Canary/update.json"; }
modline() { out | grep "^PIF_MOD=$1|"; }
new; inject; sh module/pif_check.sh snapshot; fork2 "$T/adb/modules_update"; touch "$T/adb/modules_update/playintegrityfork/disable"
chk "staged second provider switched off -> inactive, no reboot asked" 'modline playintegrityfork | grep -q "|0|inactive|disabled|26121200|0|" && modline playintegrityfix | grep -q "|1|active||45|1|"'
# switch: the running one off, the staged one on -> both need a reboot
touch "$T/adb/modules/playintegrityfix/disable"; rm -f "$T/adb/modules_update/playintegrityfork/disable"
chk "switched to the other -> restart for both, want flags follow" 'modline playintegrityfix | grep -q "|restart|disabled|45|0|" && modline playintegrityfork | grep -q "|restart|installed|26121200|1|"'
# switched back before the reboot -> nothing to reboot for
rm -f "$T/adb/modules/playintegrityfix/disable"; touch "$T/adb/modules_update/playintegrityfork/disable"
chk "switched back -> as at boot, no restart" '! out | grep -q "|restart|"'

# a first install as the root managers leave it: staged, with the new module.prop copied to the live folder and an
# "update" marker there. That copy must not make it look like an update of something that was running.
new; sh module/pif_check.sh snapshot; inject; mv "$T/adb/modules/playintegrityfix" "$T/adb/modules_update/"; mkdir -p "$T/adb/modules/playintegrityfix"
cp "$T/adb/modules_update/playintegrityfix/module.prop" "$T/adb/modules/playintegrityfix/"; : > "$T/adb/modules/playintegrityfix/update"
chk "first install with the manager's module.prop copy -> installed, not updated" '[ "$(get PIF_STATUS)" = restart ] && [ "$(get PIF_REASON)" = installed ]'
rm -f "$T/adb/omk_control/boot_modules.txt"
chk "...also without a boot snapshot" '[ "$(get PIF_REASON)" = installed ]'
mkdir -p "$T/adb/modules/playintegrityfix/zygisk"
chk "...and an update when the live folder holds the module itself" '[ "$(get PIF_REASON)" = updated ]'

# the manager and what it means for keeping two providers
new; chk "no known manager: the two are not kept together" '[ "$(get PIF_MGR)" = unknown ] && [ "$(get PIF_KEEP2)" = 0 ]'
new; printf '#!/bin/sh\n' > "$T/adb/ksud"; chmod +x "$T/adb/ksud"
chk "KernelSU: kept together" '[ "$(get PIF_MGR)" = ksu ] && [ "$(get PIF_KEEP2)" = 1 ]'
new; printf '#!/bin/sh\n' > "$T/adb/apd"; chmod +x "$T/adb/apd"
chk "APatch: kept together" '[ "$(get PIF_MGR)" = apatch ] && [ "$(get PIF_KEEP2)" = 1 ]'
chk "Magisk: not kept together" '[ "$(OMK_TEST_MGR=magisk get PIF_KEEP2)" = 0 ]'

exit $fail
