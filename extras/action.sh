#!/system/bin/sh
# Action button on this module's card: a short health check of the Oh My Keymint setup (not a Play Integrity check).
# Each line is one test: ✅ passed, ⚠️ works but worth a look, ❌ failed, ➖ not used / for information.
# Then the screen closes by itself after 10 seconds (or right away with the manager's Close / Back).
ADB="${OMK_TEST_ADB:-/data/adb}"
MODS="$ADB/modules"
# this module's folder, however the manager started the script
D="${0%/*}"; [ "$D" = "$0" ] && D=.
[ -f "$D/omk_check.sh" ] || D="$MODS/omk_control"
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
CLOSE_SECS="${OMK_TEST_CLOSE_SECS:-10}"
DL_JAR="${DL_JAR:-$D/bin/dl.jar}"
DL_APP="${DL_APP:-/system/bin/app_process}"

# One result line per second, so the checks show up one by one.
# A longer line can ask for more reading time before the next one (PACE_NEXT, e.g. 2.5 after the StrongBox line).
STEP_SECS="${OMK_TEST_STEP:-1}"
PACE_NEXT=""
pace() {
  _s="${PACE_NEXT:-$STEP_SECS}"; PACE_NEXT=""
  [ "$STEP_SECS" -gt 0 ] 2>/dev/null || return 0
  sleep "$_s" 2>/dev/null || sleep "${_s%%.*}" 2>/dev/null || sleep 1   # whole seconds if half seconds are not supported
  return 0
}
pass=0; warn=0; failc=0
ok()   { pace; echo "✅ $1"; pass=$((pass + 1)); }
wrn()  { pace; echo "⚠️ $1"; warn=$((warn + 1)); }
# Help for a code: problems of Oh My Keymint itself point to OMK's own FAQ (by qwq233), the rest to our troubleshooting page.
help_url() {
  case "$1" in
    HC-01) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#how-should-i-install-omk" ;;
    HC-02) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-happens-if-i-disable-or-uninstall-omk" ;;
    HC-03) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-should-i-check-first-when-omk-appears-not-to-work" ;;
    HC-04) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#where-are-the-active-settings" ;;
    HC-05) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#where-are-the-active-settings" ;;
    HC-06) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid" ;;
    HC-07) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid" ;;
    HC-08) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#can-i-use-omk-with-other-root-or-keystore-modules" ;;
    *) echo "https://github.com/Najip/OhMyKeymint-webui-addon/blob/main/docs/troubleshooting.md#$(printf '%s' "$1" | tr 'A-Z' 'a-z')" ;;
  esac
}
# bad CODE "text": a failed check, with its error code; the help links for all codes are printed at the end
HELP_CODES=""
bad()  { pace; echo "❌ $2 [$1]"; failc=$((failc + 1)); HELP_CODES="$HELP_CODES $1"; }
info() { pace; echo "➖ $1"; }
kv()   { printf '%s\n' "$2" | sed -n "s/^$1=//p" | head -n 1; }
# a keybox file that looks complete (never printed: only checked)
kb_ok() { [ -s "$1" ] && grep -q '<Keybox' "$1" 2>/dev/null && grep -q 'BEGIN CERTIFICATE' "$1" 2>/dev/null && grep -qi 'PRIVATE KEY' "$1" 2>/dev/null; }

echo "OhMyKeymint-webui-addon: health check"
echo "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
echo ""
echo "Checking..."

OMK=$(sh "$D/omk_check.sh" 2>/dev/null)
st=$(kv OMK_STATE "$OMK"); status=$(kv OMK_STATUS "$OMK"); reason=$(kv OMK_REASON "$OMK"); ver=$(kv OMK_VERSION "$OMK")

# 1. OhMyKeymint installed, and the original one
case "$st" in
  ok)         ok "OhMyKeymint $ver is installed (original by qwq233)" ;;
  unverified) wrn "OhMyKeymint $ver is installed, but it has no update link to check it is the original" ;;
  fork)       wrn "An OhMyKeymint fork is installed ($ver); this addon is made for the original" ;;
  *)          bad HC-01 "OhMyKeymint is not installed (install it from the Main tab)" ;;
esac

# 2. running
if [ "$st" != missing ] && [ -n "$st" ]; then
  case "$status" in
    active)  ok "OhMyKeymint is running" ;;
    restart) wrn "OhMyKeymint was just installed or updated: it starts after a reboot" ;;
    inactive)
      if [ "$reason" = disabled ]; then bad HC-02 "OhMyKeymint is switched off in the module manager"
      else bad HC-03 "OhMyKeymint is switched on but its service is not running (reboot, or check the module)"; fi ;;
    *)       [ "$reason" = noconfig ] && bad HC-04 "OhMyKeymint has not created its config yet (it does on its first start)" || wrn "OhMyKeymint state: ${status:-unknown}" ;;
  esac
fi

# 3. config files
if [ -r "$CFGDIR/config.toml" ] && [ -r "$CFGDIR/injector.toml" ]; then ok "Config files are there (config.toml, injector.toml)"
elif [ -d "$CFGDIR" ]; then bad HC-05 "A config file is missing in $CFGDIR"
else info "No OhMyKeymint config folder yet"; fi

# 4. TEE keybox
if kb_ok "$CFGDIR/keybox.xml"; then ok "TEE keybox is set and looks complete"
elif [ -e "$CFGDIR/keybox.xml" ]; then bad HC-06 "TEE keybox file looks incomplete (import it again on the Keybox tab)"
else wrn "No TEE keybox yet: OhMyKeymint uses its bundled template (import one on the Keybox tab)"; fi

# 5. StrongBox keybox (optional)
if [ -e "$CFGDIR/keybox_strongbox.xml" ]; then
  if kb_ok "$CFGDIR/keybox_strongbox.xml"; then
    ok "StrongBox keybox is set and looks complete 💪🏼 Apps that ask for StrongBox by name get it too."
    echo "   Not a promise for detectors: apps like Duck Detector also check that its chain really is a StrongBox one."
  else bad HC-07 "StrongBox keybox file looks incomplete (import it again, or remove it to follow TEE)"; fi
else ok "StrongBox keybox not set: optional. Play Integrity only needs the TEE keybox; only apps that ask for StrongBox by name would use one."; fi
PACE_NEXT=2.5   # the StrongBox line is long: more time to read it before the next check

# 6. only one keystore injector
others=$(sh "$D/tee_setup.sh" scan 2>/dev/null | sed -n 's/^TEE_OTHER=[^|]*|\([^|]*\)|[^|]*|1$/\1/p' | tr '\n' ',' | sed 's/,$//; s/,/, /g')
if [ -n "$others" ]; then bad HC-08 "Another keystore injector is switched on: $others (switch it off on the Main tab)"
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
else bad HC-09 "Built-in downloader missing (flash the latest zip): updates and installs cannot download"; fi

# 9. module files
# The WebUI folder is "webroot", or "webui" while it is linked to the OhMyKeymint card (so this card shows no second
# WebUI button); either one counts.
web=webroot; [ -f "$D/webroot/index.html" ] || { [ -f "$D/webui/index.html" ] && web=webui; }
missing=""
for f in $web/index.html $web/app.js omk_check.sh link.sh status.sh tee_setup.sh selfupdate.sh; do [ -e "$D/$f" ] || missing="$missing $f"; done
if [ -z "$missing" ]; then ok "Module files are complete"; else bad HC-10 "Module files missing:$missing (flash the zip again)"; fi

# 10. recommended pair
case "$(kv MFR_STATE "$OMK")" in
  installed) ok "RKP-Mfr-Auto-Match $(kv MFR_VERSION "$OMK") is installed (recommended pair)" ;;
  pending)   info "RKP-Mfr-Auto-Match is installed and starts after a reboot" ;;
  *)         info "RKP-Mfr-Auto-Match is not installed (optional, recommended)" ;;
esac

pace
echo ""
echo "Result: $pass passed, $warn to check, $failc failed"
if [ "$failc" -gt 0 ]; then
  echo ""
  echo "Help for each problem:"
  for c in $HELP_CODES; do echo "  $c: $(help_url "$c")"; done
fi

# Close by itself, counting from the moment the checks are done.
# APatch shows the output while the script runs and closes the screen by itself when the script ends successfully,
# so the script waits there. KernelSU, KernelSU Next, SukiSU, Magisk and MMRL may show the output only once the script
# has ended, and they keep the screen open: so the script ends right away and a background step waits, then sends one
# Back press, but only while that manager is still the app in front.
echo ""
echo "This screen closes in $CLOSE_SECS seconds. To close it now, tap Close or press Back."
if [ "$APATCH" = true ] && [ "$MMRL" != true ]; then
  [ "$CLOSE_SECS" -gt 0 ] 2>/dev/null && sleep "$CLOSE_SECS"
  exit 0
fi
[ -n "$OMK_TEST_CLOSE_SECS" ] && exit 0
CLOSER='sleep "$1"; f=$(dumpsys window 2>/dev/null | grep -m 1 mCurrentFocus)
case "$f" in
  *me.weishu.kernelsu/*|*com.rifsxd.ksunext/*|*com.sukisu.ultra/*|*com.topjohnwu.magisk/*|*com.dergoogler.mmrl/*|*com.dergoogler.mmrl.wx/*) input keyevent 4 ;;
esac'
# detached, so it keeps running after this script (and the manager's shell for it) has ended
if command -v setsid >/dev/null 2>&1; then
  setsid sh -c "$CLOSER" closer "$CLOSE_SECS" </dev/null >/dev/null 2>&1 &
else
  ( trap '' HUP; sh -c "$CLOSER" closer "$CLOSE_SECS" ) </dev/null >/dev/null 2>&1 &
fi
exit 0
