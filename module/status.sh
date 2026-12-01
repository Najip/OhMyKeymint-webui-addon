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
tmp="$PROP.status.tmp"
grep -v '^description=' "$PROP" > "$tmp" && printf 'description=[%s] %s\n' "$tag" "$base" >> "$tmp" && cat "$tmp" > "$PROP"
rm -f "$tmp"
exit 0
