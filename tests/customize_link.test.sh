#!/bin/sh
# Fixture test for the volume-key questions and their effects in customize.sh (link or separate; Tricky Addon is left alone).
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d)
ASK="$T/ask.sh"; APPLY="$T/apply.sh"
sed -n '/^# Choices (volume keys/,/^# Extract everything/p' module/customize.sh > "$ASK"
sed -n '/^# Apply the choices/,/^# (Re)start the new-app monitor/p' module/customize.sh > "$APPLY"
M="$T/adb/modules"; export OMK_TEST_ADB="$T/adb"
reset() {
  rm -rf "$T/adb"; mkdir -p "$M/oh_my_keymint" "$M/omk_control/webroot" "$T/adb/omk_control"
  : > "$M/omk_control/webroot/index.html"; cp module/link.sh "$M/omk_control/link.sh"
}
ta() { mkdir -p "$M/TA_utl/webui"; printf 'id=TA_utl\nversion=v5\n' > "$M/TA_utl/module.prop"; ln -sfn "$M/TA_utl/webui" "$M/oh_my_keymint/webroot"; }
# run KEYS : runs both parts the way the installer does and prints what the installer printed
run() { ( ui_print() { echo "$1"; }; ADB="$T/adb"; HOME_DIR="$T/adb/omk_control"; LIVE_DIR="$M/omk_control"; HOT_OK=1
  export OMK_TEST_ADB="$T/adb"; OMK_TEST_KEYFILE="$T/keys"; printf '%s\n' $1 > "$OMK_TEST_KEYFILE"; . "$ASK"; . "$APPLY" ); }
st() { sh "$M/omk_control/link.sh" status | sed -n "s/^$1=//p"; }

# --- the OMK card has no WebUI: linked right away, nothing asked (keys given must stay unused)
reset
OUT=$(run "down")
chk "no WebUI on the card -> linked without asking" 'echo "$OUT" | grep -q "has no WebUI" && ! echo "$OUT" | grep -q "Volume UP" && [ "$(st LINK_KIND)" = ours ]'
chk "... and the key press was not consumed" 'grep -q "^down$" "$T/keys" 2>/dev/null || [ "$(cat "$T/keys")" = down ]'

# --- someone chose "separate" earlier (link_omk = 0): ask, default separate
reset; echo 0 > "$T/adb/omk_control/link_omk"
OUT=$(run "")
chk "earlier choice was separate -> asked, no key = separate" 'echo "$OUT" | grep -q "Volume UP" && [ "$(st LINK_KIND)" = none ]'
reset; echo 0 > "$T/adb/omk_control/link_omk"; run "up" >/dev/null
chk "... Volume UP -> linked" '[ "$(st LINK_KIND)" = ours ]'
reset; echo 0 > "$T/adb/omk_control/link_omk"; run "down" >/dev/null
chk "... Volume DOWN -> separate" '[ "$(st LINK_KIND)" = none ]'

# --- Tricky Addon installed (its link is on the OMK card): it is never removed or marked, only the link question is asked
reset; ta
OUT=$(run "")
chk "Tricky Addon: no removal question, no mark" '! echo "$OUT" | grep -qi "remove it" && [ ! -f "$M/TA_utl/remove" ]'
chk "... asked where; no key = separate, TA link untouched" 'echo "$OUT" | grep -q "Where should" && [ "$(st LINK_KIND)" = tricky ]'
reset; ta; run "up" >/dev/null
chk "Volume UP -> ours replaces the TA link, TA stays installed" '[ ! -f "$M/TA_utl/remove" ] && [ -d "$M/TA_utl" ] && [ "$(st LINK_KIND)" = ours ]'
chk "switching ours off later gives the TA link back" 'sh "$M/omk_control/link.sh" off >/dev/null; [ "$(st LINK_KIND)" = tricky ]'
reset; ta; run "down" >/dev/null
chk "Volume DOWN -> separate, TA link untouched" '[ "$(st LINK_KIND)" = tricky ] && [ ! -f "$M/TA_utl/remove" ]'
reset; ta; touch "$M/TA_utl/remove"
OUT=$(run "")
chk "a Tricky Addon the manager is removing is left as it is" '[ ! -L "$M/oh_my_keymint/webroot" ] || [ -f "$M/TA_utl/remove" ]'

# --- OMK ships its own WebUI (some forks): not asked, never taken over, ours on its own card
reset; mkdir -p "$M/oh_my_keymint/webroot"; : > "$M/oh_my_keymint/webroot/index.html"
OUT=$(run "up")
chk "OMK brings its own WebUI -> not asked, left alone" '! echo "$OUT" | grep -q "Volume UP" && echo "$OUT" | grep -q "brings its own WebUI" && [ "$(st LINK_KIND)" = dir ] && [ ! -e "$T/adb/omk_control/link/orig_dir" ]'
chk "... nothing chosen yet -> marker to link once the card is free" '[ -f "$T/adb/omk_control/link_when_free" ]'
reset; echo 1 > "$T/adb/omk_control/link_omk"; mkdir -p "$M/oh_my_keymint/webroot"; : > "$M/oh_my_keymint/webroot/index.html"
OUT=$(run "up")
chk "... even with the wish to link, which is kept" '[ "$(st LINK_KIND)" = dir ] && [ "$(cat "$T/adb/omk_control/link_omk")" = 1 ] && [ ! -f "$T/adb/omk_control/link_when_free" ]'

# --- update while linked: stays linked, no question
reset; echo 1 > "$T/adb/omk_control/link_omk"; sh "$M/omk_control/link.sh" on >/dev/null
OUT=$(run "")
chk "update while linked -> stays linked, no question" 'echo "$OUT" | grep -q "staying linked" && [ "$(st LINK_KIND)" = ours ]'



# --- started by the WebUI update button (marker file): nothing is asked, earlier choices are kept
reset; ta; touch "$T/adb/omk_control/auto_update"
OUT=$(run "up up")
chk "update from the WebUI: no questions, Tricky Addon kept" '! echo "$OUT" | grep -q "Volume" && [ ! -f "$M/TA_utl/remove" ]'
chk "... and the key answers were not consumed" '[ "$(wc -l < "$T/keys")" -ge 2 ]'
chk "... card stays as it was" '[ "$(st LINK_KIND)" = tricky ]'
reset; echo 1 > "$T/adb/omk_control/link_omk"; sh "$M/omk_control/link.sh" on >/dev/null; touch "$T/adb/omk_control/auto_update"
run "" >/dev/null
chk "update from the WebUI while linked -> stays linked" '[ "$(st LINK_KIND)" = ours ]'

# --- real key reading, with a fake getevent: the countdown runs, and a key press ends the wait early
FN="$T/fn.sh"; sed -n '/^ask_key() {/,/^}/p' module/customize.sh > "$FN"
mkdir -p "$T/bin"
printf '#!/bin/sh\nsleep 2\necho "/dev/input/event3: EV_KEY       KEY_VOLUMEDOWN       DOWN"\nsleep 30\n' > "$T/bin/getevent"; chmod +x "$T/bin/getevent"
t0=$(date +%s)
OUT=$( ( ui_print() { echo "$1"; }; OMK_TMP="$T"; KEY_WAIT=7.5; KEY_STEPS=15; PATH="$T/bin:$PATH"; unset OMK_TEST_KEYFILE; . "$FN"; ask_key; echo "KEY=$KEY" ) )
t1=$(date +%s)
chk "key press seen (fake Volume DOWN after 2 s)" 'echo "$OUT" | grep -q "^KEY=down$"'
chk "waiting is announced and counted down" 'echo "$OUT" | grep -q "You have 7.5 seconds" && echo "$OUT" | grep -q "7.5 \.\.\."'
chk "returns right after the press, not after the full wait" '[ $((t1 - t0)) -le 5 ]'
chk "the reader process is cleaned up" '! ls "$T"/omk_key.* >/dev/null 2>&1'
printf '#!/bin/sh\nsleep 30\n' > "$T/bin/getevent"
t0=$(date +%s)
OUT=$( ( ui_print() { echo "$1"; }; OMK_TMP="$T"; KEY_WAIT=4; KEY_STEPS=8; PATH="$T/bin:$PATH"; unset OMK_TEST_KEYFILE; . "$FN"; ask_key; echo "KEY=$KEY" ) )
t1=$(date +%s)
chk "no key -> none after the full wait" 'echo "$OUT" | grep -q "^KEY=none$" && [ $((t1 - t0)) -ge 3 ]'

rm -rf "$T"
exit $fail
