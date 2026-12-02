#!/system/bin/sh
# Action button on this module's card: a short health check of the Oh My Keymint setup (not a Play Integrity check).
# Each line is one test: ✅ passed, ⚠️ works but worth a look, ❌ failed, ➖ not used / for information.
# Then the screen closes by itself after 10 seconds (or right away with the manager's Close / Back).
ADB="${OMK_TEST_ADB:-/data/adb}"
D="${0%/*}"
MODS="$ADB/modules"
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
CLOSE_SECS="${OMK_TEST_CLOSE_SECS:-10}"
DL_JAR="${DL_JAR:-$D/bin/dl.jar}"
DL_APP="${DL_APP:-/system/bin/app_process}"

pass=0; warn=0; failc=0
ok()   { echo "✅ $1"; pass=$((pass + 1)); }
wrn()  { echo "⚠️ $1"; warn=$((warn + 1)); }
bad()  { echo "❌ $1"; failc=$((failc + 1)); }
info() { echo "➖ $1"; }
kv()   { printf '%s\n' "$2" | sed -n "s/^$1=//p" | head -n 1; }
# a keybox file that looks complete (never printed: only checked)
kb_ok() { [ -s "$1" ] && grep -q '<Keybox' "$1" 2>/dev/null && grep -q 'BEGIN CERTIFICATE' "$1" 2>/dev/null && grep -qi 'PRIVATE KEY' "$1" 2>/dev/null; }

echo "OhMyKeymint-webui-addon: health check"
echo "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
echo ""

OMK=$(sh "$D/omk_check.sh" 2>/dev/null)
st=$(kv OMK_STATE "$OMK"); status=$(kv OMK_STATUS "$OMK"); reason=$(kv OMK_REASON "$OMK"); ver=$(kv OMK_VERSION "$OMK")

# 1. OhMyKeymint installed, and the original one
case "$st" in
  ok)         ok "OhMyKeymint $ver is installed (original by qwq233)" ;;
  unverified) wrn "OhMyKeymint $ver is installed, but it has no update link to check it is the original" ;;
  fork)       wrn "An OhMyKeymint fork is installed ($ver); this addon is made for the original" ;;
  *)          bad "OhMyKeymint is not installed (install it from the Main tab)" ;;
esac

# 2. running
if [ "$st" != missing ] && [ -n "$st" ]; then
  case "$status" in
    active)  ok "OhMyKeymint is running" ;;
    restart) wrn "OhMyKeymint was just installed or updated: it starts after a reboot" ;;
    inactive)
      if [ "$reason" = disabled ]; then bad "OhMyKeymint is switched off in the module manager"
      else bad "OhMyKeymint is switched on but its service is not running (reboot, or check the module)"; fi ;;
    *)       [ "$reason" = noconfig ] && bad "OhMyKeymint has not created its config yet (it does on its first start)" || wrn "OhMyKeymint state: ${status:-unknown}" ;;
  esac
fi

# 3. config files
if [ -r "$CFGDIR/config.toml" ] && [ -r "$CFGDIR/injector.toml" ]; then ok "Config files are there (config.toml, injector.toml)"
elif [ -d "$CFGDIR" ]; then bad "A config file is missing in $CFGDIR"
else info "No OhMyKeymint config folder yet"; fi

# 4. TEE keybox
if kb_ok "$CFGDIR/keybox.xml"; then ok "TEE keybox is set and looks complete"
elif [ -e "$CFGDIR/keybox.xml" ]; then bad "TEE keybox file looks incomplete (import it again on the Keybox tab)"
else wrn "No TEE keybox yet: OhMyKeymint uses its bundled template (import one on the Keybox tab)"; fi

# 5. StrongBox keybox (optional)
if [ -e "$CFGDIR/keybox_strongbox.xml" ]; then
  if kb_ok "$CFGDIR/keybox_strongbox.xml"; then ok "StrongBox keybox is set and looks complete"
  else bad "StrongBox keybox file looks incomplete (import it again, or remove it to follow TEE)"; fi
else info "StrongBox keybox not set: StrongBox follows the TEE keybox (normal)"; fi

# 6. only one keystore injector
others=$(sh "$D/tee_setup.sh" scan 2>/dev/null | sed -n 's/^TEE_OTHER=[^|]*|\([^|]*\)|[^|]*|1$/\1/p' | tr '\n' ',' | sed 's/,$//; s/,/, /g')
if [ -n "$others" ]; then bad "Another keystore injector is switched on: $others (switch it off on the Main tab)"
else ok "No other keystore injector is switched on"; fi

# 7. this WebUI on the OhMyKeymint card
LK=$(sh "$D/link.sh" 2>/dev/null)
case "$(kv LINK_KIND "$LK")" in
  ours)   ok "This WebUI opens from the OhMyKeymint card" ;;
  tricky) info "The OhMyKeymint card opens Tricky Addon's WebUI (this one is on its own card)" ;;
  *)      info "This WebUI is on its own card only" ;;
esac

# 8. downloader for updates and installs
if [ -f "$DL_JAR" ] && [ -x "$DL_APP" ]; then ok "Built-in downloader is ready (updates and installs work without curl)"
elif command -v curl >/dev/null 2>&1; then wrn "Built-in downloader missing, curl is used instead (flash the latest zip to fix)"
else bad "Built-in downloader missing (flash the latest zip): updates and installs cannot download"; fi

# 9. module files
missing=""
for f in webroot/index.html webroot/app.js omk_check.sh link.sh status.sh tee_setup.sh selfupdate.sh; do [ -e "$D/$f" ] || missing="$missing $f"; done
if [ -z "$missing" ]; then ok "Module files are complete"; else bad "Module files missing:$missing (flash the zip again)"; fi

# 10. recommended pair
case "$(kv MFR_STATE "$OMK")" in
  installed) ok "RKP-Mfr-Auto-Match $(kv MFR_VERSION "$OMK") is installed (recommended pair)" ;;
  pending)   info "RKP-Mfr-Auto-Match is installed and starts after a reboot" ;;
  *)         info "RKP-Mfr-Auto-Match is not installed (optional, recommended)" ;;
esac

echo ""
echo "Result: $pass passed, $warn to check, $failc failed"
[ "$failc" -gt 0 ] && echo "Details and fixes: open this module's WebUI."

# Close by itself. APatch closes this screen on its own when the script ends successfully. KernelSU, KernelSU Next,
# SukiSU, Magisk and MMRL keep it open, so one Back press is sent, but only while that manager is still in front.
echo ""
echo "This screen closes in $CLOSE_SECS seconds. To close it now, tap Close or press Back."
[ "$CLOSE_SECS" -gt 0 ] 2>/dev/null && sleep "$CLOSE_SECS"
if [ "$APATCH" = true ] && [ "$MMRL" != true ]; then exit 0; fi
[ -n "$OMK_TEST_CLOSE_SECS" ] && exit 0
(
  sleep 1
  focus=$(dumpsys window 2>/dev/null | grep -m 1 mCurrentFocus)
  case "$focus" in
    *me.weishu.kernelsu/*|*com.rifsxd.ksunext/*|*com.sukisu.ultra/*|*com.topjohnwu.magisk/*|*com.dergoogler.mmrl/*|*com.dergoogler.mmrl.wx/*)
      input keyevent 4 ;;
  esac
) >/dev/null 2>&1 &
exit 0
