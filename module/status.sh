#!/system/bin/sh
# Writes the OhMyKeymint status (and an important-update note, if any) into this module's
# description, so the module manager shows it on the module card.
# Called at boot (service.sh), after install (customize.sh) and by the WebUI.
ADB="${OMK_TEST_ADB:-/data/adb}"
LIVE="$ADB/modules/omk_control"
PROP="$LIVE/module.prop"
HERE="${0%/*}"
[ -f "$PROP" ] || exit 0
[ -f "$HERE/omk_check.sh" ] || HERE="$LIVE"

info=$(sh "$HERE/omk_check.sh" 2>/dev/null)
get() { printf '%s\n' "$info" | sed -n "s/^$1=//p" | head -n 1; }

case "$(get OMK_STATUS)" in
  active)   st="✅ Active" ;;
  restart)  st="🔄 Needs restart" ;;
  inactive) st="💤 Inactive" ;;
  error)    st="⚠️ Error" ;;
  *)        st="🔍 No OMK found" ;;
esac
ver=$(get OMK_VERSION)
case "$(get MFR_STATE)" in
  installed|pending) mfr="🟢 RKP-Mfr-Auto-Match" ;;
  disabled)          mfr="⏸️ RKP-Mfr-Auto-Match disabled" ;;
  error)             mfr="⚠️ RKP-Mfr-Auto-Match error" ;;
  *)                 mfr="🟡 RKP-Mfr-Auto-Match not installed" ;;
esac
# The StrongBox hide companion is optional and advanced: shown on the card only when it is actually there.
case "$(get SBHIDE_STATE)" in
  installed) sbh=" · 🟢 StrongBox Hider" ;;
  pending)   sbh=" · 🔄 StrongBox Hider" ;;
  disabled)  sbh=" · ⏸️ StrongBox Hider off" ;;
  error)     sbh=" · ⚠️ StrongBox Hider" ;;
  *)         sbh="" ;;
esac
# Notes written by the WebUI after a manual check of the update links (one line each): an OMK update, and a newer release of this addon.
extra=""
for f in update.note self_update.note; do
  n=$(head -n 1 "$ADB/omk_control/$f" 2>/dev/null | tr -d '\r')
  [ -n "$n" ] && extra="$extra · $n"
done
tag="$st"
[ -n "$ver" ] && tag="$tag · OMK $ver"
tag="$tag · $mfr$sbh$extra"
# The same without the OMK version, for the OMK card (it already shows its own version).
otag="🧩 WebUI addon · $st · $mfr$sbh$extra"

# While this WebUI is the default WebUI of the OhMyKeymint card, this module's own card has no WebUI (no Open button).
# Its description then says so in one short line (no OMK version, that card shows its own) and points to the OMK card.
# Keep SHORT_SEPARATE equal to the description in module.prop.
SHORT_SEPARATE="WebUI addon for OhMyKeymint. Installs fine even without OMK (greyed out until it is there)."
# The Action button (health check) is only in builds made with it switched on (.github/action-button)
ACT=""; [ -f "$HERE/action.sh" ] && ACT=" ▶️ Action: optional quick health check."
full="[$tag] $SHORT_SEPARATE$ACT"
if [ -f "$HERE/link.sh" ]; then
  ls=$(sh "$HERE/link.sh" status 2>/dev/null)
  if [ "$(printf '%s\n' "$ls" | sed -n 's/^LINK_KIND=//p')" = ours ] && [ "$(printf '%s\n' "$ls" | sed -n 's/^LINK_WANT=//p')" = 1 ]; then
    full="🔗 Default WebUI of OhMyKeymint (open it from that card) · $st · $mfr$sbh$extra${ACT:+ ·$ACT}"
  fi
fi
tmp="$PROP.status.$$.tmp"
LOG="$ADB/omk_control/status.log"
mkdir -p "$ADB/omk_control" 2>/dev/null
result="written"
if grep -v '^description=' "$PROP" > "$tmp" 2>/dev/null && printf 'description=%s\n' "$full" >> "$tmp"; then
  # Replace the file in one step (same folder), like the module manager expects.
  cmp -s "$tmp" "$PROP" && result="unchanged" || mv -f "$tmp" "$PROP" 2>/dev/null || result="FAILED to replace module.prop"
else
  result="FAILED to build the new module.prop"
fi
rm -f "$tmp" 2>/dev/null
# While this WebUI is linked on the OhMyKeymint card, that card shows the status too (its original description is kept
# and put back when the link is switched off or this module is uninstalled).
[ -f "$HERE/link.sh" ] && sh "$HERE/link.sh" desc "$otag" >/dev/null 2>&1
# One line about the last run, so a missing status can be diagnosed: cat /data/adb/omk_control/status.log
printf '%s %s: %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$result" "$tag" > "$LOG" 2>/dev/null
exit 0
