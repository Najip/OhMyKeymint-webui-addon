#!/bin/sh
# Fixture tests for module/strongbox.sh: the Hide StrongBox control stores the chosen apps and writes the
# companion scope file (resolved uids, or the word "all"); it only writes when the companion is installed.
cd "$(dirname "$0")/.."
S="module/strongbox.sh"
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

T=$(mktemp -d)
export OMK_TEST_ADB="$T/adb" OMK_TEST_SBDIR="$T/sb" OMK_TEST_UIDS="$T/uids"
H="$T/adb/omk_control"; SCOPE="$T/sb/hide_strongbox"; TGT="$H/strongbox_targets"
cat > "$T/uids" <<EOF
com.eltavine.duckdetector 10497
com.example.one 10110
com.example.two 10222
EOF
reset() { rm -rf "$T/adb" "$T/sb"; }
companion() { mkdir -p "$T/adb/modules/sbhide_ks2"; echo "id=sbhide_ks2" > "$T/adb/modules/sbhide_ks2/module.prop"; }
val() { sh "$S" "$1" 2>&1 | sed -n "s/^$2=//p" | head -n 1; }

# --- companion detection ---
reset
chk "no companion: absent"      '[ "$(val status SB_COMPANION)" = absent ]'
companion
chk "companion present: installed" '[ "$(val status SB_COMPANION)" = installed ]'
touch "$T/adb/modules/sbhide_ks2/disable"
chk "companion disabled"        '[ "$(val status SB_COMPANION)" = disabled ]'
rm -f "$T/adb/modules/sbhide_ks2/disable"
mkdir -p "$T/adb/modules_update/sbhide_ks2"; echo id=sbhide_ks2 > "$T/adb/modules_update/sbhide_ks2/module.prop"
chk "companion pending"         '[ "$(val status SB_COMPANION)" = pending ]'
rm -rf "$T/adb/modules_update/sbhide_ks2"

# --- set with companion present: targets stored, scope written as resolved uids ---
reset; companion
sh "$S" set "com.eltavine.duckdetector,com.example.one" >/dev/null 2>&1
chk "set: targets stored"       'grep -q "^com.eltavine.duckdetector$" "$TGT" && grep -q "^com.example.one$" "$TGT"'
chk "set: scope has both uids"  'grep -qw 10497 "$SCOPE" && grep -qw 10110 "$SCOPE"'
chk "set: status SB_ON=1"       '[ "$(val status SB_ON)" = 1 ]'
chk "set: scope file 0644"      '[ "$(stat -c %a "$SCOPE")" = 644 ]'

# --- an unresolvable package is skipped ---
reset; companion
sh "$S" set "com.example.two,com.not.installed" >/dev/null 2>&1
chk "unknown pkg skipped"       '[ "$(cat "$SCOPE")" = 10222 ]'

# --- the word "all" ---
reset; companion
sh "$S" set all >/dev/null 2>&1
chk "all: scope is 'all'"       '[ "$(cat "$SCOPE")" = all ]'

# --- off clears both ---
sh "$S" off >/dev/null 2>&1
chk "off: targets gone"         '[ ! -f "$TGT" ]'
chk "off: scope gone"           '[ ! -f "$SCOPE" ]'

# --- companion absent: targets stored, no scope, SB_ON=0 ---
reset
sh "$S" set "com.eltavine.duckdetector" >/dev/null 2>&1
chk "no companion: targets kept" 'grep -q duckdetector "$TGT"'
chk "no companion: no scope"     '[ ! -f "$SCOPE" ]'
chk "no companion: SB_ON=0"      '[ "$(val status SB_ON)" = 0 ]'

# --- apply rewrites the scope from stored targets (boot, or the app's uid changed) ---
companion
sed -i 's/duckdetector 10497/duckdetector 10499/' "$T/uids"
sh "$S" apply >/dev/null 2>&1
chk "apply: scope uses the new uid" 'grep -qw 10499 "$SCOPE"'

# --- device StrongBox-support flag (SB_HW), overridable for the test ---
chk "hw flag honours override 0" '[ "$(OMK_TEST_SBHW=0 sh "$S" status | sed -n "s/^SB_HW=//p")" = 0 ]'
chk "hw flag honours override 1" '[ "$(OMK_TEST_SBHW=1 sh "$S" status | sed -n "s/^SB_HW=//p")" = 1 ]'

# --- usage ---
chk "usage"                     'sh "$S" nonsense >/dev/null 2>&1; [ $? = 2 ]'

rm -rf "$T"
[ "$fail" = 0 ] && echo "strongbox.test.sh: all ok" || echo "strongbox.test.sh: FAILURES"
exit $fail
