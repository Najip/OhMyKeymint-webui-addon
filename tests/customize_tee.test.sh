#!/bin/sh
# Fixture test for the keystore-injector question in customize.sh: asked only when another injector is switched on,
# default is no, Up = replace/disable, started-from-WebUI never asks; nothing is ever removed.
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d)
ASK="$T/ask.sh"; APPLY="$T/apply.sh"
sed -n '/^# Choices (volume keys/,/^# Extract everything/p' module/customize.sh > "$ASK"
sed -n '/^# Apply the choices/,/^# (Re)start the new-app monitor/p' module/customize.sh > "$APPLY"
ZIPFILE="$T/pkg.zip"; (cd module && zip -q "$ZIPFILE" tee_setup.sh)
M="$T/adb/modules"; export OMK_TEST_ADB="$T/adb"
reset() {
  rm -rf "$T/adb"; mkdir -p "$M/omk_control/webroot" "$T/adb/omk_control" "$T/tmp"
  : > "$M/omk_control/webroot/index.html"; cp module/link.sh module/tee_setup.sh "$M/omk_control/"
  echo 1 > "$T/adb/omk_control/link_omk"   # keeps the WebUI-link question out of the way
}
inj() { mkdir -p "$M/$1"; printf 'id=%s\nname=%s\nversion=v1\n' "$1" "$2" > "$M/$1/module.prop"; }
# run STATE DISABLED KEYS
run() { ( ui_print() { echo "$1"; }; ADB="$T/adb"; HOME_DIR="$T/adb/omk_control"; LIVE_DIR="$M/omk_control"; HOT_OK=1
  OMK_TMP="$T/tmp"; OMK_INFO="OMK_STATE=$1
OMK_DISABLED=$2"; omk() { printf '%s\n' "$OMK_INFO" | sed -n "s/^OMK_$1=//p" | head -n 1; }
  export OMK_TEST_ADB="$T/adb"; OMK_TEST_KEYFILE="$T/keys"; printf '%s\n' $3 > "$OMK_TEST_KEYFILE"; . "$ASK"; . "$APPLY"; echo "TEE_ACT=$TEE_ACT" ); }

reset
OUT=$(run missing 0 "up")
chk "no engine at all -> asks to install OMK, default is install" 'echo "$OUT" | grep -q "No keystore engine is installed" && echo "$OUT" | grep -q "TEE_ACT=none"'
reset; OUT=$(run missing 0 "")
chk "... no key = install" 'echo "$OUT" | grep -q "TEE_ACT=replace"'
reset; OUT=$(run missing 0 "down")
chk "... Volume DOWN = install" 'echo "$OUT" | grep -q "TEE_ACT=replace"'
reset; OUT=$(run ok 0 "up")
chk "OMK already installed and on, no other engine -> nothing asked" '! echo "$OUT" | grep -q "No keystore engine" && echo "$OUT" | grep -q "TEE_ACT=none"'
reset; OUT=$(run ok 1 "up")
chk "OMK installed but switched off by the user -> nothing asked" '! echo "$OUT" | grep -q "No keystore engine"'
reset; OUT=$(run fork 0 "")
chk "a fork of OMK is there -> nothing asked" '! echo "$OUT" | grep -q "No keystore engine"'
reset; : > "$T/adb/omk_control/auto_update"; OUT=$(run missing 0 "")
chk "started from the WebUI -> nothing asked, nothing installed" '! echo "$OUT" | grep -q "No keystore engine" && echo "$OUT" | grep -q "TEE_ACT=none"'
reset; OUT=$(run missing 0 "up")
chk "... Volume UP = no" 'echo "$OUT" | grep -q "TEE_ACT=none" && echo "$OUT" | grep -q "greyed out until"'

reset; inj tricky_store "Tricky Store"
OUT=$(run missing 0 "")
chk "other injector, OMK missing -> asked, names it" 'echo "$OUT" | grep -q "Tricky Store v1" && echo "$OUT" | grep -q "Replace it with the original OhMyKeymint"'
chk "... no key = no (nothing disabled)" 'echo "$OUT" | grep -q "TEE_ACT=none" && [ ! -f "$M/tricky_store/disable" ]'
OUT=$(run missing 0 "down")
chk "... Volume DOWN = no" 'echo "$OUT" | grep -q "TEE_ACT=none" && [ ! -f "$M/tricky_store/disable" ]'
OUT=$(run missing 0 "up")
chk "... Volume UP = replace (the download itself runs after the install)" 'echo "$OUT" | grep -q "TEE_ACT=replace" && echo "$OUT" | grep -q "downloaded and installed right after" && [ ! -f "$M/tricky_store/disable" ]'

reset; inj tricky_store "Tricky Store"
OUT=$(run ok 0 "up")
chk "OMK installed too -> asks to switch the other off; UP disables it, files stay" 'echo "$OUT" | grep -q "Switch the other one off" && [ -f "$M/tricky_store/disable" ] && [ -f "$M/tricky_store/module.prop" ] && [ ! -f "$M/tricky_store/remove" ]'
reset; inj tricky_store "Tricky Store"
OUT=$(run ok 0 "")
chk "... no key = left as it is" 'echo "$OUT" | grep -q "TEE_ACT=none" && [ ! -f "$M/tricky_store/disable" ]'
reset; inj tricky_store "Tricky Store"
OUT=$(run ok 1 "up")
chk "OMK installed but switched off by the user -> the other one is theirs, not asked" '! echo "$OUT" | grep -q "Switch the other one off" && [ ! -f "$M/tricky_store/disable" ]'

reset; inj tricky_store "Tricky Store"; : > "$M/tricky_store/disable"
OUT=$(run missing 0 "up")
chk "an injector that is already switched off is not a conflict (the install question is asked instead)" '! echo "$OUT" | grep -q "Another keystore injector" && echo "$OUT" | grep -q "No keystore engine"'

reset; inj tricky_store "Tricky Store"; mkdir -p "$M/TA_utl"; printf 'id=TA_utl\nname=Tricky Addon\nversion=v5\n' > "$M/TA_utl/module.prop"
OUT=$(run missing 0 "")
chk "Tricky Addon: announced, nothing changed while the answer is no" 'echo "$OUT" | grep -q "Tricky Addon needs Tricky Store" && [ ! -f "$M/TA_utl/disable" ] && [ ! -f "$M/TA_utl/remove" ]'
reset; inj tricky_store "Tricky Store"; mkdir -p "$M/TA_utl"; printf 'id=TA_utl\nname=Tricky Addon\nversion=v5\n' > "$M/TA_utl/module.prop"; inj oh_my_keymint "OhMyKeymint"
OUT=$(run ok 0 "up")
chk "Tricky Store switched off -> Tricky Addon off with it, nothing removed" '[ -f "$M/tricky_store/disable" ] && [ -f "$M/TA_utl/disable" ] && [ ! -f "$M/TA_utl/remove" ] && [ -f "$M/TA_utl/module.prop" ]'

reset; inj tricky_store "Tricky Store"; : > "$T/adb/omk_control/auto_update"
OUT=$(run missing 0 "up")
chk "started from the WebUI -> never asked, nothing changed" 'echo "$OUT" | grep -q "nothing is changed here" && echo "$OUT" | grep -q "TEE_ACT=none" && [ ! -f "$M/tricky_store/disable" ]'

reset; inj tricky_store "Tricky Store"
OUT=$(run fork 0 "up")
chk "a fork of OMK is installed -> treated as OMK: asked to switch the other off, never to replace" '! echo "$OUT" | grep -q "Replace it" && echo "$OUT" | grep -q "Switch the other one off" && echo "$OUT" | grep -q "TEE_ACT=disable"'

# --- OMK is installed right after: no "where" question, no unlink; the link comes from tee_setup.sh afterwards
reset; rm -f "$T/adb/omk_control/link_omk"; rm -rf "$M/oh_my_keymint"
OUT=$(run missing 0 "")
chk "OMK missing + install: WebUI will be default on its card, unmodified OMK, no link question" 'echo "$OUT" | grep -q "becomes the default WebUI" && echo "$OUT" | grep -q "nothing in it" && echo "$OUT" | grep -q "qwq233" && ! echo "$OUT" | grep -q "Where should this WebUI"'
reset; echo 0 > "$T/adb/omk_control/link_omk"; rm -rf "$M/oh_my_keymint"
OUT=$(run missing 0 "")
chk "... but an earlier 'separate' choice is respected (asked as before)" '! echo "$OUT" | grep -q "becomes the default WebUI" && echo "$OUT" | grep -q "Where should this WebUI"'

rm -rf "$T"
exit $fail
