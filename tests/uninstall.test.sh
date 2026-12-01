#!/bin/sh
# Fixture test for module/uninstall.sh: cleans our files, never OMK's own.
cd "$(dirname "$0")/.." || exit 1
fail=0
T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg"
mkdir -p "$T/adb/omk_control/backup" "$T/adb/omk_control/keyboxes" "$T/adb/modules/omk_control/webroot.new.1" "$T/cfg"
: > "$T/adb/omk_control/backup/config.toml.1"; : > "$T/adb/omk_control/keyboxes/a.xml"
for f in config.toml injector.toml keybox.xml keybox_strongbox.xml; do echo keep > "$T/cfg/$f"; done
for f in keybox.xml.incoming.tmp keybox_strongbox.xml.incoming.tmp config.toml.new injector.toml.new; do : > "$T/cfg/$f"; done
# a running monitor must be stopped by the uninstall
sh -c 'sleep 60 & wait' autotarget & FAKE=$!
echo "$FAKE" > "$T/adb/omk_control/autotarget.pid"
sleep 1
sh module/uninstall.sh; rc=$?
sleep 1
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
chk "monitor process stopped" '! kill -0 "$FAKE" 2>/dev/null || grep -q "^State:.Z" /proc/$FAKE/status 2>/dev/null'
chk "exit code 0" '[ $rc -eq 0 ]'
chk "backups and keybox library removed" '[ ! -e "$T/adb/omk_control" ]'
chk "temp leftovers removed" '[ -z "$(ls "$T"/cfg/*.tmp "$T"/cfg/*.new 2>/dev/null)" ]'
chk "staging leftovers removed" '[ -z "$(ls -d "$T"/adb/modules/omk_control/webroot.* 2>/dev/null)" ]'
chk "OMK own files untouched" '[ "$(cat "$T/cfg/config.toml" "$T/cfg/injector.toml" "$T/cfg/keybox.xml" "$T/cfg/keybox_strongbox.xml" | sort -u)" = "keep" ]'
sh module/uninstall.sh; chk "safe to run twice" '[ $? -eq 0 ]'
exit $fail
