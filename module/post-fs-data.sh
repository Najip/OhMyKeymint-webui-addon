#!/system/bin/sh
# Apply the StrongBox feature mask (check 1) before the framework reads the feature list, when Hide
# StrongBox is enabled (at least one target app chosen). PackageManager caches features at boot, so
# this has to run in post-fs-data. The HAL stop (check 3), the kernel helper (check 2) and the
# keystore2 scope (check 4) are applied after boot by service.sh -> strongbox.sh apply.
MODDIR="${0%/*}"
TARGETS=/data/adb/omk_control/strongbox_targets
if [ -s "$TARGETS" ] && grep -q '[^[:space:]]' "$TARGETS" 2>/dev/null; then
  [ -f "$MODDIR/sbhide_sys.sh" ] && sh "$MODDIR/sbhide_sys.sh" masks
fi
exit 0
