#!/bin/sh
# Fixture test for link.sh: our WebUI on the Oh My Keymint card, and putting the card back as it was.
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d)
export OMK_TEST_ADB="$T/adb"
M="$T/adb/modules"
OMK="$M/oh_my_keymint"; TA="$M/TA_utl"; OURS="$M/omk_control"
mkdir -p "$OMK" "$OURS/webroot" "$T/adb/omk_control"
echo "<html>ours</html>" > "$OURS/webroot/index.html"
L() { sh module/link.sh "$@"; }
val() { printf '%s\n' "$1" | sed -n "s/^$2=//p"; }

# --- nothing on the OMK card
chk "no webroot -> kind none" '[ "$(val "$(L status)" LINK_KIND)" = none ]'
chk "TA absent" '[ "$(val "$(L status)" TA_STATE)" = absent ]'
chk "on -> ok" '[ "$(val "$(L on)" LINK_RESULT)" = ok ]'
chk "link points to ours" '[ "$(readlink "$OMK/webroot")" = "$OURS/webroot" ]'
chk "kind ours, wanted" 'S=$(L status); [ "$(val "$S" LINK_KIND)" = ours ] && [ "$(val "$S" LINK_WANT)" = 1 ]'
chk "page reachable through the link" 'grep -q ours "$OMK/webroot/index.html"'
chk "on twice is fine" '[ "$(val "$(L on)" LINK_RESULT)" = ok ] && [ "$(readlink "$OMK/webroot")" = "$OURS/webroot" ]'
chk "off -> OMK has no webroot again" 'L off >/dev/null; [ ! -e "$OMK/webroot" ] && [ ! -L "$OMK/webroot" ]'
chk "off clears the wish" '[ ! -f "$T/adb/omk_control/link/orig_kind" ] && [ "$(cat "$T/adb/omk_control/link_omk")" = 0 ]'

# --- Tricky Addon linked its folder there (what it does at boot)
mkdir -p "$TA/webui"; echo "<html>ta</html>" > "$TA/webui/index.html"
printf 'id=TA_utl\nname=Tricky Addon - Update Target List\nversion=v5.0\nauthor=KOWX712\n' > "$TA/module.prop"
ln -s "$TA/webui" "$OMK/webroot"
chk "Tricky Addon link detected" 'S=$(L status); [ "$(val "$S" LINK_KIND)" = tricky ] && [ "$(val "$S" TA_STATE)" = installed ] && [ "$(val "$S" TA_VERSION)" = v5.0 ]'
L on >/dev/null
chk "on replaces the TA link with ours" '[ "$(readlink "$OMK/webroot")" = "$OURS/webroot" ]'
chk "TA folder itself untouched" 'grep -q ta "$TA/webui/index.html"'
# TA runs again at boot: it sees a webroot and does nothing. We simulate "someone removed our link" and a sync.
rm -f "$OMK/webroot"; ln -s "$TA/webui" "$OMK/webroot"
L sync >/dev/null
chk "sync puts ours back when it is wanted" '[ "$(readlink "$OMK/webroot")" = "$OURS/webroot" ]'
chk "off puts the TA link back" 'L off >/dev/null; [ "$(readlink "$OMK/webroot")" = "$TA/webui" ]'
chk "sync does nothing when not wanted" 'L sync >/dev/null; [ "$(readlink "$OMK/webroot")" = "$TA/webui" ]'
# TA gone before off: nothing dangling is created
L on >/dev/null; rm -rf "$TA"
L off >/dev/null
chk "TA gone -> card ends up with no webroot" '[ ! -e "$OMK/webroot" ] && [ ! -L "$OMK/webroot" ]'

# --- OMK ships a real webroot folder
mkdir -p "$OMK/webroot"; echo "<html>omk</html>" > "$OMK/webroot/index.html"
chk "real folder detected" '[ "$(val "$(L status)" LINK_KIND)" = dir ]'
L on >/dev/null
chk "real folder moved aside, ours linked" '[ -L "$OMK/webroot" ] && grep -q ours "$OMK/webroot/index.html"'
chk "off moves the original folder back" 'L off >/dev/null; [ -d "$OMK/webroot" ] && [ ! -L "$OMK/webroot" ] && grep -q omk "$OMK/webroot/index.html"'
rm -rf "$OMK/webroot"

# --- guards
printf x > "$OMK/webroot"
chk "a plain file there -> blocked, nothing changed" '[ "$(val "$(L on)" LINK_RESULT)" = blocked ] && [ -f "$OMK/webroot" ] && [ ! -L "$OMK/webroot" ]'
rm -f "$OMK/webroot"
mv "$OURS/webroot/index.html" "$OURS/webroot/index.bak"
chk "our webroot missing -> noweb" '[ "$(val "$(L on)" LINK_RESULT)" = noweb ]'
mv "$OURS/webroot/index.bak" "$OURS/webroot/index.html"
mv "$OMK" "$OMK.gone"
chk "OMK missing -> noomk" '[ "$(val "$(L on)" LINK_RESULT)" = noomk ] && [ "$(val "$(L status)" LINK_OMK)" = absent ]'
mv "$OMK.gone" "$OMK"

# --- removing Tricky Addon (done by the manager on the next reboot)
mkdir -p "$TA/webui"; printf 'id=TA_utl\nversion=v5.0\n' > "$TA/module.prop"
chk "ta-remove marks it" 'L ta-remove >/dev/null; [ -f "$TA/remove" ] && [ "$(val "$(L status)" TA_STATE)" = removing ]'
chk "ta-keep undoes it" 'L ta-keep >/dev/null; [ ! -f "$TA/remove" ] && [ "$(val "$(L status)" TA_STATE)" = installed ]'
chk "ta-remove with TA absent -> absent" 'rm -rf "$TA"; [ "$(val "$(L ta-remove)" LINK_RESULT)" = absent ]'

rm -rf "$T"
exit $fail
