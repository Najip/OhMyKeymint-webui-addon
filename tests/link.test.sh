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
chk "link points to ours" '[ "$(readlink "$OMK/webroot")" = "$OURS/webui" ]'
chk "kind ours, wanted" 'S=$(L status); [ "$(val "$S" LINK_KIND)" = ours ] && [ "$(val "$S" LINK_WANT)" = 1 ]'
chk "page reachable through the link" 'grep -q ours "$OMK/webroot/index.html"'
chk "own card has no webroot while linked" '[ ! -e "$OURS/webroot" ] && [ -f "$OURS/webui/index.html" ]'
chk "on twice is fine" '[ "$(val "$(L on)" LINK_RESULT)" = ok ] && [ "$(readlink "$OMK/webroot")" = "$OURS/webui" ]'
chk "off -> our webroot is back, webui gone" 'L off >/dev/null; [ -f "$OURS/webroot/index.html" ] && [ ! -e "$OURS/webui" ]'
L on >/dev/null
chk "off -> OMK has no webroot again" 'L off >/dev/null; [ ! -e "$OMK/webroot" ] && [ ! -L "$OMK/webroot" ]'
chk "off clears the wish" '[ ! -f "$T/adb/omk_control/link/orig_kind" ] && [ "$(cat "$T/adb/omk_control/link_omk")" = 0 ]'

# --- update while linked: a fresh webroot arrives next to the old webui
L on >/dev/null
mkdir -p "$OURS/webroot"; echo "<html>ours2</html>" > "$OURS/webroot/index.html"
L sync >/dev/null
chk "fresh webroot replaces webui, link kept" '[ ! -e "$OURS/webroot" ] && grep -q ours2 "$OMK/webroot/index.html" && [ "$(readlink "$OMK/webroot")" = "$OURS/webui" ]'
# OMK removed: our WebUI goes back on our own card
mv "$OMK" "$OMK.gone"; L sync >/dev/null
chk "OMK gone -> our card has its webroot back" '[ -f "$OURS/webroot/index.html" ] && [ ! -e "$OURS/webui" ]'
mv "$OMK.gone" "$OMK"; L sync >/dev/null
chk "OMK back -> linked again, own card without webroot" '[ ! -e "$OURS/webroot" ] && [ "$(readlink "$OMK/webroot")" = "$OURS/webui" ]'
# older versions linked straight to our webroot: still seen as ours, and moved over by on
rm -f "$OMK/webroot"; L off >/dev/null
ln -s "$OURS/webroot" "$OMK/webroot"
chk "old link to our webroot seen as ours" '[ "$(val "$(L status)" LINK_KIND)" = ours ]'
L off >/dev/null
chk "old-style link removed by off" '[ ! -e "$OMK/webroot" ] && [ ! -L "$OMK/webroot" ] && [ -f "$OURS/webroot/index.html" ]'

# --- Tricky Addon linked its folder there (what it does at boot)
mkdir -p "$TA/webui"; echo "<html>ta</html>" > "$TA/webui/index.html"
printf 'id=TA_utl\nname=Tricky Addon - Update Target List\nversion=v5.0\nauthor=KOWX712\n' > "$TA/module.prop"
ln -s "$TA/webui" "$OMK/webroot"
chk "Tricky Addon link detected" 'S=$(L status); [ "$(val "$S" LINK_KIND)" = tricky ] && [ "$(val "$S" TA_STATE)" = installed ] && [ "$(val "$S" TA_VERSION)" = v5.0 ]'
L on >/dev/null
chk "on replaces the TA link with ours" '[ "$(readlink "$OMK/webroot")" = "$OURS/webui" ]'
chk "TA folder itself untouched" 'grep -q ta "$TA/webui/index.html"'
# TA runs again at boot: it sees a webroot and does nothing. We simulate "someone removed our link" and a sync.
rm -f "$OMK/webroot"; ln -s "$TA/webui" "$OMK/webroot"
L sync >/dev/null
chk "sync puts ours back when it is wanted" '[ "$(readlink "$OMK/webroot")" = "$OURS/webui" ]'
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


# --- the OMK card's description carries our status while linked, and the original comes back
mkdir -p "$OMK"; printf 'id=oh_my_keymint\nname=Oh My Keymint\nversion=1.3.0\nauthor=James Clef\ndescription=Custom keystore implementation\n' > "$OMK/module.prop"
rm -rf "$OMK/webroot"
odesc() { sed -n 's/^description=//p' "$OMK/module.prop"; }
L on >/dev/null; L desc "🧩 WebUI addon · ✅ Active" >/dev/null
chk "linked -> OMK card shows our status, then its own text" '[ "$(odesc)" = "[🧩 WebUI addon · ✅ Active] Custom keystore implementation" ]'
chk "other module.prop lines untouched" 'grep -q "^author=James Clef$" "$OMK/module.prop" && grep -q "^version=1.3.0$" "$OMK/module.prop" && [ "$(grep -c "^description=" "$OMK/module.prop")" = 1 ]'
L desc "🧩 WebUI addon · 💤 Inactive" >/dev/null
chk "status changes do not stack" '[ "$(odesc)" = "[🧩 WebUI addon · 💤 Inactive] Custom keystore implementation" ]'
# OMK was updated: the manager wrote a new module.prop with a new description
printf 'id=oh_my_keymint\nversion=1.4.0\ndescription=New text from OMK\n' > "$OMK/module.prop"
L desc "S" >/dev/null
chk "OMK update -> the new text becomes the original" '[ "$(odesc)" = "[S] New text from OMK" ]'
chk "off -> original description back" 'L off >/dev/null; [ "$(odesc)" = "New text from OMK" ]'
chk "off removes the saved state" '[ ! -d "$T/adb/omk_control/link" ]'
L on >/dev/null; L desc "X" >/dev/null
chk "linked again -> shown again" '[ "$(odesc)" = "[X] New text from OMK" ]'
printf 'id=oh_my_keymint\nversion=1.5.0\ndescription=Changed by OMK update\n' > "$OMK/module.prop"
L off >/dev/null
chk "off never overwrites a description OMK changed itself" '[ "$(odesc)" = "Changed by OMK update" ]'
L on >/dev/null; L off >/dev/null; L desc "Y" >/dev/null
chk "not linked -> desc leaves the card alone" '[ "$(odesc)" = "Changed by OMK update" ]'

# --- removing Tricky Addon (done by the manager on the next reboot)
mkdir -p "$TA/webui"; printf 'id=TA_utl\nversion=v5.0\n' > "$TA/module.prop"
chk "ta-remove marks it" 'L ta-remove >/dev/null; [ -f "$TA/remove" ] && [ "$(val "$(L status)" TA_STATE)" = removing ]'
chk "ta-keep undoes it" 'L ta-keep >/dev/null; [ ! -f "$TA/remove" ] && [ "$(val "$(L status)" TA_STATE)" = installed ]'
chk "ta-remove with TA absent -> absent" 'rm -rf "$TA"; [ "$(val "$(L ta-remove)" LINK_RESULT)" = absent ]'

rm -rf "$T"
exit $fail
