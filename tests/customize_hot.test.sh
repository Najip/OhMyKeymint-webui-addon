#!/bin/sh
# Fixture test for the hot-install copy in customize.sh: every file the live module needs lands in the live folder,
# including bin/dl.jar (the downloader), and the WebUI is swapped in.
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d)
sed -n '/^HOT_OK=0$/,/^# Apply the choices/p' module/customize.sh > "$T/hot.sh"
mkdir -p "$T/stage" "$T/live"
cp -r module/. "$T/stage/"
mkdir -p "$T/stage/bin"; echo jar > "$T/stage/bin/dl.jar"
( ui_print() { :; }; MODPATH="$T/stage"; LIVE_DIR="$T/live"; . "$T/hot.sh"; echo "$HOT_OK" > "$T/hot_ok" )
chk "hot install reported" '[ "$(cat "$T/hot_ok")" = 1 ]'
for f in omk_check.sh status.sh service.sh autotarget.sh pif_check.sh link.sh selfupdate.sh tee_setup.sh debuglog.sh uninstall.sh module.prop webroot/index.html; do
  chk "copied $f" '[ -f "$T/live/$f" ]'
done
chk "copied bin/dl.jar (downloader)" '[ "$(cat "$T/live/bin/dl.jar" 2>/dev/null)" = jar ]'
# every script the WebUI or the boot script calls must be in the copy list
for f in module/*.sh; do b=${f##*/}; [ "$b" = customize.sh ] && continue
  chk "every module script is copied: $b" '[ -f "$T/live/$b" ]'
done
# Official hot-install path: when the manager can hot-install (HOT_API=1), the block
# must request it and NOT hand-copy into the live dir (ksud does the swap itself).
mkdir -p "$T/stage2" "$T/live2"
cp -r module/. "$T/stage2/"
OUT=$( ui_print() { :; }; HOT_API=1; MODPATH="$T/stage2"; LIVE_DIR="$T/live2"; . "$T/hot.sh"
       echo "req=$MODULE_HOT_INSTALL_REQUEST run=$MODULE_HOT_RUN_SCRIPT src=$SRC ok=$HOT_OK" )
chk "hot-API requests official install" 'echo "$OUT" | grep -q "req=true"'
chk "hot-API sets the run script" 'echo "$OUT" | grep -q "run=omk_hot.sh"'
chk "hot-API runs from the staged dir" 'echo "$OUT" | grep -q "src=$T/stage2"'
chk "hot-API reports hot install" 'echo "$OUT" | grep -q "ok=1"'
chk "hot-API does NOT hand-copy into the live dir" '[ -z "$(ls -A "$T/live2")" ]'
rm -rf "$T"
exit $fail
