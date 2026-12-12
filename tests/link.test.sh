#!/bin/sh
# Fixture test for link.sh: our WebUI on the OhMyKeymint card, and putting the card back as it was.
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

# --- OMK ships its own WebUI (a real webroot folder with index.html, e.g. the ITxiao6666 fork): never taken over
mkdir -p "$OMK/webroot"; echo "<html>omk</html>" > "$OMK/webroot/index.html"
chk "own WebUI detected" '[ "$(val "$(L status)" LINK_KIND)" = dir ] && [ "$(val "$(L status)" LINK_OWN)" = 1 ]'
chk "on refuses (ownweb), its WebUI stays, ours stays on our card" '[ "$(val "$(L on)" LINK_RESULT)" = ownweb ] && [ -d "$OMK/webroot" ] && [ ! -L "$OMK/webroot" ] && grep -q omk "$OMK/webroot/index.html" && [ -f "$OURS/webroot/index.html" ]'
echo 1 > "$T/adb/omk_control/link_omk"; L sync >/dev/null
chk "sync with the wish to link still leaves it alone" '[ ! -L "$OMK/webroot" ] && grep -q omk "$OMK/webroot/index.html" && [ -f "$OURS/webroot/index.html" ]'
# taken over by an older version: the folder was put aside and ours linked
mkdir -p "$T/adb/omk_control/link"; mv "$OMK/webroot" "$T/adb/omk_control/link/orig_dir"; echo dir > "$T/adb/omk_control/link/orig_kind"
mv "$OURS/webroot" "$OURS/webui"; ln -s "$OURS/webui" "$OMK/webroot"
chk "taken over before: status says hidden" '[ "$(val "$(L status)" LINK_OWN)" = hidden ]'
L sync >/dev/null
chk "sync gives its WebUI back, ours back on our card, wish kept" '[ -d "$OMK/webroot" ] && [ ! -L "$OMK/webroot" ] && grep -q omk "$OMK/webroot/index.html" && [ -f "$OURS/webroot/index.html" ] && [ ! -e "$OURS/webui" ] && [ "$(cat "$T/adb/omk_control/link_omk")" = 1 ]'
rm -rf "$OMK/webroot"; L sync >/dev/null
chk "back to an OMK without a WebUI: the wish links ours again" '[ -L "$OMK/webroot" ] && grep -q ours "$OMK/webroot/index.html"'
L off >/dev/null; rm -rf "$OMK/webroot"
# installed while a fork had its own WebUI, nothing chosen (installer marker), then switched to the original
rm -f "$T/adb/omk_control/link_omk"; mkdir -p "$OMK/webroot"; echo "<html>omk</html>" > "$OMK/webroot/index.html"; : > "$T/adb/omk_control/link_when_free"
L sync >/dev/null
chk "marker + fork WebUI still there -> left alone, marker kept" '[ ! -L "$OMK/webroot" ] && [ -f "$T/adb/omk_control/link_when_free" ]'
rm -rf "$OMK/webroot"; L sync >/dev/null
chk "marker + free card -> linked, marker gone" '[ -L "$OMK/webroot" ] && grep -q ours "$OMK/webroot/index.html" && [ ! -f "$T/adb/omk_control/link_when_free" ]'
L off >/dev/null; rm -rf "$OMK/webroot"; : > "$T/adb/omk_control/link_when_free"; L sync >/dev/null
chk "marker but a saved no (off) -> not linked" '[ ! -e "$OMK/webroot" ] && [ "$(cat "$T/adb/omk_control/link_omk")" = 0 ] && [ ! -f "$T/adb/omk_control/link_when_free" ]'
# a real folder without index.html is not a WebUI: it can still be put aside and comes back with off
mkdir -p "$OMK/webroot"; echo x > "$OMK/webroot/readme"
L on >/dev/null
chk "folder without a WebUI moved aside, ours linked" '[ -L "$OMK/webroot" ] && grep -q ours "$OMK/webroot/index.html"'
chk "off moves that folder back" 'L off >/dev/null; [ -d "$OMK/webroot" ] && [ ! -L "$OMK/webroot" ] && [ -f "$OMK/webroot/readme" ]'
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
mkdir -p "$OMK"; printf 'id=oh_my_keymint\nname=OhMyKeymint\nversion=1.3.0\nauthor=James Clef\ndescription=Custom keystore implementation\n' > "$OMK/module.prop"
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
# --- our logo as the OMK card's WebUI icon (KernelSU home screen shortcut) while linked
L on >/dev/null; L desc "W" >/dev/null
chk "linked -> OMK gets our webuiIcon" 'grep -qx "webuiIcon=webroot/logo.png" "$OMK/module.prop" && [ "$(grep -c "^webuiIcon=" "$OMK/module.prop")" = 1 ]'
printf 'id=oh_my_keymint\nversion=1.6.0\ndescription=After an OMK update' > "$OMK/module.prop"
L desc "Z" >/dev/null
chk "OMK update rewrote module.prop -> icon added again, on its own line" 'grep -qx "webuiIcon=webroot/logo.png" "$OMK/module.prop" && grep -q "^description=\[Z\] After an OMK update$" "$OMK/module.prop"'
chk "off -> icon line removed" 'L off >/dev/null; ! grep -q "^webuiIcon=" "$OMK/module.prop"'
printf 'id=oh_my_keymint\nwebuiIcon=icon.png\ndescription=Own icon\n' > "$OMK/module.prop"
L on >/dev/null; L desc "Q" >/dev/null
chk "OMK with its own icon is left alone" 'grep -qx "webuiIcon=icon.png" "$OMK/module.prop" && [ "$(grep -c "^webuiIcon=" "$OMK/module.prop")" = 1 ]'
L off >/dev/null
chk "...and keeps it after off" 'grep -qx "webuiIcon=icon.png" "$OMK/module.prop"'

# --- after a hot install where the manager swapped in a fresh module folder (fresh webroot, no webui): sync puts it right
rm -rf "$OMK"; mkdir -p "$OMK"; printf 'id=oh_my_keymint\n' > "$OMK/module.prop"
L on >/dev/null
rm -rf "$OURS"; mkdir -p "$OURS/webroot"; echo "<html>new</html>" > "$OURS/webroot/index.html"
chk "fresh swap: OMK link is dangling" '[ ! -f "$OMK/webroot/index.html" ]'
L sync >/dev/null
chk "sync after the swap: new files on the OMK card, own card hidden again" 'grep -q new "$OMK/webroot/index.html" && [ ! -e "$OURS/webroot" ] && [ -f "$OURS/webui/index.html" ]'
chk "the post-install script runs that sync" 'grep -q "link.sh\" sync" module/omk_hot.sh'
L off >/dev/null

# --- Tricky Addon state (it is only reported, never changed by us)
mkdir -p "$TA/webui"; printf 'id=TA_utl\nversion=v5.0\n' > "$TA/module.prop"
chk "TA installed" '[ "$(val "$(L status)" TA_STATE)" = installed ]'
touch "$TA/remove"
chk "TA marked for removal by the manager -> removing" '[ "$(val "$(L status)" TA_STATE)" = removing ]'
rm -f "$TA/remove"; touch "$TA/disable"
chk "TA disabled -> disabled" '[ "$(val "$(L status)" TA_STATE)" = disabled ]'
rm -rf "$TA"
chk "TA uninstalled by the user -> absent" '[ "$(val "$(L status)" TA_STATE)" = absent ]'
chk "no more ta-remove / ta-keep commands (nothing is touched)" 'mkdir -p "$TA"; L ta-remove >/dev/null; [ ! -f "$TA/remove" ]; rm -rf "$TA"'

# --- Tricky Addon installed again after it was gone: our link is switched off, our own card gets its WebUI back
rm -rf "$TA" "$OMK/webroot" "$T/adb/modules_update"; rm -f "$T/adb/omk_control/ta_seen"
mkdir -p "$OMK"; rm -rf "$OURS/webui"; mkdir -p "$OURS/webroot"; echo "<html>ours</html>" > "$OURS/webroot/index.html"
L status >/dev/null          # first look: TA absent is remembered, nothing else happens
L on >/dev/null
chk "linked while Tricky Addon is absent" '[ "$(val "$(L status)" LINK_KIND)" = ours ] && [ ! -e "$OURS/webroot" ]'
mkdir -p "$TA/webui"; echo "<html>ta</html>" > "$TA/webui/index.html"; printf 'id=TA_utl\nname=Tricky Addon\nversion=v5.1\n' > "$TA/module.prop"
S=$(L status)
chk "TA installed again -> link switched off" '[ "$(val "$S" LINK_WANT)" = 0 ] && [ "$(val "$S" LINK_KIND)" != ours ]'
chk "... our own card has its WebUI (Open button) again" '[ -f "$OURS/webroot/index.html" ] && [ ! -e "$OURS/webui" ]'
chk "... TA still reported, with its version" '[ "$(val "$S" TA_STATE)" = installed ] && [ "$(val "$S" TA_VERSION)" = v5.1 ]'
# TA's own boot linking now puts its WebUI on the OMK card; then the user replaces it explicitly, TA stays installed
ln -s "$TA/webui" "$OMK/webroot"
L on >/dev/null
chk "replace: ours on the OMK card, Tricky Addon not removed" '[ "$(val "$(L status)" LINK_KIND)" = ours ] && [ -d "$TA/webui" ] && [ ! -f "$TA/remove" ]'
chk "... and a later status does not undo it (TA was already there)" '[ "$(val "$(L status)" LINK_KIND)" = ours ] && [ "$(val "$(L status)" LINK_WANT)" = 1 ]'
# a pending install (waiting for a reboot) counts as present too
L off >/dev/null; rm -rf "$TA" "$OMK/webroot"; L status >/dev/null; L on >/dev/null
mkdir -p "$T/adb/modules_update/TA_utl"; printf 'id=TA_utl\nversion=v5.2\n' > "$T/adb/modules_update/TA_utl/module.prop"
S=$(L status)
chk "TA pending install detected -> link switched off" '[ "$(val "$S" LINK_WANT)" = 0 ] && [ "$(val "$S" TA_STATE)" = installed ] && [ "$(val "$S" TA_VERSION)" = v5.2 ]'
# TA that was there all along does not switch a deliberate link off
rm -rf "$T/adb/modules_update"; mkdir -p "$TA/webui"; L status >/dev/null; L on >/dev/null; L sync >/dev/null
chk "TA there all along -> link stays on" '[ "$(val "$(L status)" LINK_KIND)" = ours ]'
# one that is on its way out counts as gone
touch "$TA/remove"; L status >/dev/null; rm -f "$TA/remove"
chk "marked for removal, then back -> counts as installed again" '[ "$(val "$(L status)" LINK_WANT)" = 0 ]'

rm -rf "$T"
exit $fail
