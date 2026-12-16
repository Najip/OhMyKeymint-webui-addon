#!/bin/sh
# Fixture test for module/patch_sync.sh (patch dates that follow PIF's date) and its use by the new-app monitor.
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
new() {
  T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg" OMK_TEST_BOOTID_FILE="$T/bootid"; echo boot-1 > "$T/bootid"
  mkdir -p "$T/adb/modules/playintegrityfork/zygisk" "$T/adb/modules_update" "$T/adb/omk_control" "$T/cfg"
  printf 'id=playintegrityfork\nname=Play Integrity Fork\nversion=v19\nversionCode=190001\nauthor=osm0sis & chiteroman @ xda-developers\n' > "$T/adb/modules/playintegrityfork/module.prop"
  : > "$T/adb/modules/playintegrityfork/classes.dex"
  pif 2026-12-05
  # OMK's own layout: secrets, a comment after a value, and a Windows line end that must all stay as they are
  printf 'version = 3\n\n[main]\nlog_level = "debug"\n\n[crypto]\nroot_kek_seed = "SEED-SECRET"\n\n[trust]\nos_version = "auto"\nsecurity_patch = "2026-11-05"  # set on the Trust tab\nos_patchlevel = "auto"\nvendor_patchlevel = "2026-11-05"\r\nboot_patchlevel = "auto"\nvb_key = "auto"\n\n[device]\nbrand = "Xiaomi"\nsecurity_patch_note = "x"\n' > "$T/cfg/config.toml"
  cp "$T/cfg/config.toml" "$T/orig.toml"
}
pif() { printf 'MODEL=Pixel 9a\nSECURITY_PATCH=%s\nro.build.version.security_patch=%s\n' "$1" "$1" > "$T/adb/modules/playintegrityfork/custom.pif.prop"; }
ps_() { sh module/patch_sync.sh "$@"; }
val() { sed -n "s/^$1=//p"; }
cfgv() { sed -n "/^\[trust\]/,/^\[/s/^$1 = \"\([^\"]*\)\".*/\1/p" "$T/cfg/config.toml"; }
follow() { cat "$T/adb/omk_control/patch_follow" 2>/dev/null; }

new
chk "nothing follows: sync is off, nothing written" '[ "$(ps_ sync | val PATCH_RESULT)" = off ] && cmp -s "$T/cfg/config.toml" "$T/orig.toml"'
chk "set: only keys holding a date are recorded" '[ "$(ps_ set security_patch vendor_patchlevel boot_patchlevel vb_key | val PATCH_FOLLOW)" = "security_patch vendor_patchlevel" ]'
chk "state lists them with the date written last" 'ps_ state | grep -qx "PATCH_FOLLOW=security_patch vendor_patchlevel" && ps_ state | grep -qx "PATCH_LAST_security_patch=2026-11-05"'
R=$(ps_ sync test)
chk "sync: PIF's date written" '[ "$(echo "$R" | val PATCH_RESULT)" = synced ] && [ "$(echo "$R" | val PATCH_DATE)" = 2026-12-05 ] && [ "$(echo "$R" | val PATCH_FROM)" = playintegrityfork ]'
chk "sync: both following keys changed" '[ "$(cfgv security_patch)" = 2026-12-05 ] && [ "$(sed -n "s/^vendor_patchlevel = \"\([^\"]*\)\".*/\1/p" "$T/cfg/config.toml")" = 2026-12-05 ]'
chk "sync: only those two lines differ, comment, line end and secrets kept" '[ "$(diff "$T/orig.toml" "$T/cfg/config.toml" | grep -c "^[<>]")" = 4 ] && grep -q "# set on the Trust tab" "$T/cfg/config.toml" && grep -q "$(printf "vendor_patchlevel = \"2026-12-05\"\r")" "$T/cfg/config.toml" && grep -q SEED-SECRET "$T/cfg/config.toml"'
chk "sync: [device] and keys that only look alike untouched" 'grep -q "^security_patch_note = \"x\"" "$T/cfg/config.toml" && grep -q "^os_patchlevel = \"auto\"" "$T/cfg/config.toml"'
chk "sync: backup kept, named for Tools > Backups" 'ls "$T/adb/omk_control/backup/" | grep -q "^config\.toml\.20" && cmp -s "$T/adb/omk_control/backup/$(ls "$T/adb/omk_control/backup/" | head -n 1)" "$T/orig.toml"'
chk "sync: the follow file records the new date" 'follow | grep -qx "security_patch=2026-12-05" && follow | grep -qx "vendor_patchlevel=2026-12-05"'
chk "sync: logged" 'grep -q "security_patch=2026-11-05 vendor_patchlevel=2026-11-05 -> 2026-12-05 from playintegrityfork (custom.pif.prop)" "$T/adb/omk_control/patch_sync.log"'
chk "sync again: same, nothing written" 'cp "$T/cfg/config.toml" "$T/now.toml"; [ "$(ps_ sync | val PATCH_RESULT)" = same ] && cmp -s "$T/cfg/config.toml" "$T/now.toml"'
chk "no lock or temp file left" '[ -z "$(ls -A "$T/adb/omk_control" | grep -E "lock|\.tmp")" ]'

# a date this addon did not write: that key stops following, the other keeps going
sed -i 's/^vendor_patchlevel = "2026-12-05"/vendor_patchlevel = "2025-01-01"/' "$T/cfg/config.toml"; pif 2027-01-05
R=$(ps_ sync)
chk "elsewhere: the changed key is let go, the other is synced" '[ "$(echo "$R" | val PATCH_RESULT)" = synced ] && [ "$(echo "$R" | val PATCH_STOPPED)" = vendor_patchlevel ] && [ "$(cfgv security_patch)" = 2027-01-05 ] && grep -q "^vendor_patchlevel = \"2025-01-01\"" "$T/cfg/config.toml"'
chk "elsewhere: follow file without that key" '[ "$(follow)" = "security_patch=2027-01-05" ]'
sed -i 's/^security_patch = "2027-01-05"/security_patch = "auto"/' "$T/cfg/config.toml"
chk "elsewhere: the last one let go -> elsewhere, follow file gone" '[ "$(ps_ sync | val PATCH_RESULT)" = elsewhere ] && [ ! -f "$T/adb/omk_control/patch_follow" ] && [ "$(cfgv security_patch)" = auto ]'

# in step whoever wrote it: PIF's own date is never taken for someone else's
new; ps_ set security_patch >/dev/null; sed -i 's/^security_patch = "2026-11-05"/security_patch = "2026-12-05"/' "$T/cfg/config.toml"
chk "a key already on PIF's date stays followed" '[ "$(ps_ sync | val PATCH_RESULT)" = same ] && [ "$(follow)" = "security_patch=2026-12-05" ]'

# nothing to follow, no config, odd values
new; ps_ set security_patch >/dev/null; rm -f "$T/adb/modules/playintegrityfork/custom.pif.prop"
chk "no PIF date: nopif, config untouched, still following" '[ "$(ps_ sync | val PATCH_RESULT)" = nopif ] && cmp -s "$T/cfg/config.toml" "$T/orig.toml" && [ "$(follow)" = "security_patch=2026-11-05" ]'
mv "$T/cfg/config.toml" "$T/cfg/away.toml"
chk "no config.toml yet: noconfig" '[ "$(ps_ sync | val PATCH_RESULT)" = noconfig ] && [ ! -f "$T/cfg/config.toml" ]'
new; ps_ set security_patch >/dev/null; sed -i 's/^security_patch = "2026-11-05".*/security_patch = 2026-11-05/' "$T/cfg/config.toml"; cp "$T/cfg/config.toml" "$T/odd.toml"
chk "a bare (unquoted) date: odd, nothing written" '[ "$(ps_ sync | val PATCH_RESULT)" = odd ] && cmp -s "$T/cfg/config.toml" "$T/odd.toml"'
new; ps_ set security_patch >/dev/null; printf 'MODEL=x\nSECURITY_PATCH=2026-13-05\n' > "$T/adb/modules/playintegrityfork/custom.pif.prop"
chk "a date OMK would reject (month 13): nothing written" '[ "$(ps_ sync | val PATCH_RESULT)" = nopif ] && cmp -s "$T/cfg/config.toml" "$T/orig.toml"'
new; printf 'version = 3\n[trust]\nsecurity_patch = "2026-11-05"\nsecurity_patch = "2026-10-05"\n' > "$T/cfg/config.toml"; cp "$T/cfg/config.toml" "$T/dup.toml"
printf 'security_patch=2026-11-05\n' > "$T/adb/omk_control/patch_follow"
chk "a key twice in [trust]: odd, nothing written" '[ "$(ps_ sync | val PATCH_RESULT)" = odd ] && cmp -s "$T/cfg/config.toml" "$T/dup.toml"'

# set with no key: nothing follows any more
new; ps_ set security_patch >/dev/null
chk "set with no key removes the follow file" '[ "$(ps_ set | val PATCH_FOLLOW)" = "" ] && [ ! -f "$T/adb/omk_control/patch_follow" ]'

# a lock left by a run that was killed does not hold the next one up
new; ps_ set security_patch >/dev/null; mkdir "$T/adb/omk_control/.patch_sync.lock"; echo 999999 > "$T/adb/omk_control/.patch_sync.lock/pid"
S=$(date +%s); R=$(ps_ sync stale); E=$(( $(date +%s) - S ))
chk "stale lock: taken over at once" '[ "$(echo "$R" | val PATCH_RESULT)" = synced ] && [ "$E" -lt 3 ] && [ ! -d "$T/adb/omk_control/.patch_sync.lock" ]'

# watch: PIF's files and config.toml
new
chk "watch: the Fork's file, /data/adb/pif.prop and config.toml" 'W=$(ps_ watch); echo "$W" | grep -q "playintegrityfork/custom.pif.prop" && echo "$W" | grep -q "$T/adb/pif.prop" && echo "$W" | grep -q "$T/cfg/config.toml"'

# the new-app monitor does the following in the background: once at its start, then on every change of PIF's date
new; ps_ set security_patch >/dev/null
printf 'x\n' > "$T/pkgs.list"; printf 'package:com.example.a\n' > "$T/pm.txt"
export OMK_TEST_PKGLIST="$T/pkgs.list" OMK_TEST_PM="$T/pm.txt" OMK_TEST_INTERVAL=1
mkdir -p "$T/mod"; cp module/autotarget.sh module/patch_sync.sh module/pif_check.sh module/debuglog.sh "$T/mod/"
sh "$T/mod/autotarget.sh" start
n=0; until [ "$(cfgv security_patch)" = 2026-12-05 ] || [ "$n" -ge 10 ]; do sleep 1; n=$((n + 1)); done
chk "monitor: syncs once when it starts" '[ "$(cfgv security_patch)" = 2026-12-05 ]'
sleep 1; pif 2027-02-05
n=0; until [ "$(cfgv security_patch)" = 2027-02-05 ] || [ "$n" -ge 10 ]; do sleep 1; n=$((n + 1)); done
chk "monitor: follows a new print within a few looks" '[ "$(cfgv security_patch)" = 2027-02-05 ]'
cp "$T/cfg/config.toml" "$T/before.toml"; sleep 3
chk "monitor: no change, no write (no second backup)" 'cmp -s "$T/cfg/config.toml" "$T/before.toml" && [ "$(ls "$T/adb/omk_control/backup/" | grep -c "^config\.toml\.")" = 2 ]'
sh "$T/mod/autotarget.sh" stop
unset OMK_TEST_PKGLIST OMK_TEST_PM OMK_TEST_INTERVAL

exit $fail
