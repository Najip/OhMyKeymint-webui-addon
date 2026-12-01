#!/bin/sh
# Fixture test for the Play Integrity provider lines the installer prints (the block in customize.sh).
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d)
ZIPFILE="$T/pkg.zip"; (cd module && zip -q "$ZIPFILE" pif_check.sh)
SNIP="$T/snip.sh"
sed -n '/^# Play Integrity provider/,/^# Recommended pair/p' module/customize.sh > "$SNIP"
mod() { mkdir -p "$T/adb/modules/$1"; printf 'id=%s\nname=%s\nversion=%s\nversionCode=1\nauthor=x\n' "$1" "$2" "$3" > "$T/adb/modules/$1/module.prop"; }
run() { ( ui_print() { echo "$1"; }; abort() { echo "ABORT $1"; exit 9; }
  export OMK_TEST_ADB="$T/adb"; export OMK_TEST_BOOTID_FILE="$T/bootid"; OMK_TMP="$T/tmp"; mkdir -p "$OMK_TMP"; . "$SNIP" ); }
echo b1 > "$T/bootid"

mkdir -p "$T/adb/modules"
OUT=$(run)
chk "nothing installed -> says so" 'echo "$OUT" | grep -q "No Play Integrity provider found"'
chk "no Zygisk -> says so" 'echo "$OUT" | grep -q "Zygisk not detected"'

mod pif_kow "Play Integrity Fix [INJECT]" v4.5-inject-s; mod zygisksu "Zygisk Next" 1
OUT=$(run)
chk "one enabled -> named with version" 'echo "$OUT" | grep -q "Play Integrity provider: Play Integrity Fix \[INJECT\] v4.5-inject-s"'
chk "Zygisk present -> no warning" '! echo "$OUT" | grep -q "Zygisk not detected"'

mod playintegrityfix "Play Integrity Fork" v19; : > "$T/adb/modules/playintegrityfix/disable"
OUT=$(run)
chk "two installed, one enabled -> the enabled one is named" 'echo "$OUT" | grep -q "provider: Play Integrity Fix \[INJECT\]" && ! echo "$OUT" | grep -q "Fork"'

rm "$T/adb/modules/playintegrityfix/disable"
OUT=$(run)
chk "two enabled -> conflict" 'echo "$OUT" | grep -q "More than one Play Integrity provider"'

: > "$T/adb/modules/playintegrityfix/disable"; : > "$T/adb/modules/pif_kow/disable"
OUT=$(run)
chk "all switched off -> says so" 'echo "$OUT" | grep -q "installed but switched off (2 found)"'
exit $fail
