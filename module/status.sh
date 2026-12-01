#!/system/bin/sh
# Writes the Oh My Keymint status (and an important-update note, if any) into this module's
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
  active)   tag="✅ Active" ;;
  restart)  tag="🔄 Needs restart" ;;
  inactive) tag="💤 Inactive" ;;
  error)    tag="⚠️ Error" ;;
  *)        tag="🔍 No OMK found" ;;
esac
ver=$(get OMK_VERSION)
[ -n "$ver" ] && tag="$tag · OMK $ver"
case "$(get MFR_STATE)" in
  installed|pending) tag="$tag · 🟢 RKP-Mfr-Auto-Match" ;;
  *)                 tag="$tag · 🟡 RKP-Mfr-Auto-Match not installed" ;;
esac
# Important update note written by the WebUI after it checked the update links (one line).
note=$(head -n 1 "$ADB/omk_control/update.note" 2>/dev/null | tr -d '\r')
[ -n "$note" ] && tag="$tag · $note"

# Keep the original description: drop a previous "[...] " prefix.
base=$(sed -n 's/^description=//p' "$PROP" | head -n 1 | sed 's/^\[[^]]*\] //')
tmp="$PROP.status.$$.tmp"
LOG="$ADB/omk_control/status.log"
mkdir -p "$ADB/omk_control" 2>/dev/null
result="written"
if grep -v '^description=' "$PROP" > "$tmp" 2>/dev/null && printf 'description=[%s] %s\n' "$tag" "$base" >> "$tmp"; then
  # Replace the file in one step (same folder), like the module manager expects.
  cmp -s "$tmp" "$PROP" && result="unchanged" || mv -f "$tmp" "$PROP" 2>/dev/null || result="FAILED to replace module.prop"
else
  result="FAILED to build the new module.prop"
fi
rm -f "$tmp" 2>/dev/null
# One line about the last run, so a missing status can be diagnosed: cat /data/adb/omk_control/status.log
printf '%s %s: %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$result" "$tag" > "$LOG" 2>/dev/null
exit 0
