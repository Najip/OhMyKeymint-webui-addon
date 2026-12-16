#!/system/bin/sh
# Action button on this module's card (only in builds made with .github/action-button on): runs the same health check
# as the WebUI's Health check button (healthcheck.sh), then the screen closes by itself after 10 seconds (or right away
# with the manager's Close / Back).
D="${0%/*}"; [ "$D" = "$0" ] && D=.
[ -f "$D/healthcheck.sh" ] || D="${OMK_TEST_ADB:-/data/adb}/modules/omk_control"
CLOSE_SECS="${OMK_TEST_CLOSE_SECS:-10}"
sh "$D/healthcheck.sh"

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
  *me.weishu.kernelsu/*|*com.rifsxd.ksunext/*|*com.sukisu.nova/*|*com.sukisu.ultra/*|*com.resukisu.resukisu/*|*com.topjohnwu.magisk/*|*com.dergoogler.mmrl/*|*com.dergoogler.mmrl.wx/*) input keyevent 4 ;;
esac'
# detached, so it keeps running after this script (and the manager's shell for it) has ended
if command -v setsid >/dev/null 2>&1; then
  setsid sh -c "$CLOSER" closer "$CLOSE_SECS" </dev/null >/dev/null 2>&1 &
else
  ( trap '' HUP; sh -c "$CLOSER" closer "$CLOSE_SECS" ) </dev/null >/dev/null 2>&1 &
fi
exit 0
