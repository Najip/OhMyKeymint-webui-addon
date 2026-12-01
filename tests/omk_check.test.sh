#!/bin/sh
# Fixture tests for module/omk_check.sh
set -e
cd "$(dirname "$0")/.."
CHECK="module/omk_check.sh"
fail=0
mk() { # name author updateJson [extra-dir-file]
  T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg"
  mkdir -p "$T/adb/modules" "$T/adb/modules_update"
}
put() { # dir author updateJson
  mkdir -p "$1"; { echo "id=oh_my_keymint"; echo "name=Oh My Keymint"; echo "version=v1.2.3"; echo "author=$2"; [ -n "$3" ] && echo "updateJson=$3"; true; } > "$1/module.prop"
}
expect() { # label state source
  out=$(sh "$CHECK"); st=$(echo "$out" | sed -n 's/^OMK_STATE=//p'); so=$(echo "$out" | sed -n 's/^OMK_SOURCE=//p')
  if [ "$st" = "$2" ] && [ "$so" = "$3" ]; then echo "ok   $1 -> $st/$so"; else echo "FAIL $1: got $st/$so, wanted $2/$3"; fail=1; fi
}
OFF="https://raw.githubusercontent.com/qwq233/OhMyKeymint/changelog/update.json"
FORK="https://raw.githubusercontent.com/ITxiao6666/OhMyKeymint/changelog/update.json"

mk; expect "not installed" missing ""
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" "$OFF"; expect "official, active" ok live
mk; put "$T/adb/modules_update/oh_my_keymint" "James Clef" "$OFF"; mkdir -p "$T/adb/modules/oh_my_keymint"; touch "$T/adb/modules/oh_my_keymint/update"; expect "official, just installed (before reboot)" ok pending
mk; put "$T/adb/modules/oh_my_keymint" "James Clef,ITxiao6666" "$FORK"; expect "fork" fork live
mk; put "$T/adb/modules_update/oh_my_keymint" "James Clef,ITxiao6666" "$FORK"; expect "fork, just installed" fork pending
mk; put "$T/adb/modules/oh_my_keymint" "Someone" "$OFF"; expect "official link but other author" fork live
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" "$FORK"; expect "official author but fork link" fork live
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" ""; expect "no update link" unverified live
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" "https://RAW.githubusercontent.com/qwq233/OhMyKeymint/main/update.json"; expect "official link, different case/branch" ok live
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" "$OFF"; touch "$T/adb/modules/oh_my_keymint/remove"; expect "scheduled for removal" missing ""
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" "$OFF"; touch "$T/adb/modules/oh_my_keymint/disable"
out=$(sh "$CHECK"); echo "$out" | grep -q '^OMK_DISABLED=1$' && echo "ok   disabled flag" || { echo "FAIL disabled flag"; fail=1; }
exit $fail
