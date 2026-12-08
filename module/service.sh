#!/system/bin/sh
# Boot: (1) put our WebUI back on the OhMyKeymint card if that was chosen (link.sh, in case OMK or Tricky Addon replaced it),
# (2) refresh the status shown in the module manager once OMK has had time to start,
# (3) record the boot state of the Play Integrity provider, (4) start the small monitor that adds newly installed apps
# to the target list (autotarget.sh, switched on/off in the Targets tab). The module has no mounts and no native code.
MODDIR="${0%/*}"
[ -f "$MODDIR/link.sh" ] && sh "$MODDIR/link.sh" sync >/dev/null 2>&1
[ -f "$MODDIR/autotarget.sh" ] && sh "$MODDIR/autotarget.sh" start >/dev/null 2>&1
# Remember which Play Integrity / Zygisk modules are enabled at boot, so the WebUI can tell when a restart is needed.
[ -f "$MODDIR/pif_check.sh" ] && sh "$MODDIR/pif_check.sh" snapshot >/dev/null 2>&1
# Changes made by the Health card fixes are in effect after this boot: nothing left to undo or to reboot for.
HC_CHANGES=/data/adb/omk_control/health_changes
[ -s "$HC_CHANGES" ] && : > "$HC_CHANGES"
(
  until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 5; done
  # Other modules (Tricky Addon) may link their own WebUI a little later; ours wins when it is chosen.
  [ -f "$MODDIR/link.sh" ] && sh "$MODDIR/link.sh" sync
  # Settings the original OMK rejects (left by a fork, e.g. after switching back): without this, OMK routes no app.
  # Only for the original OMK; a fork's file is never touched. Backup first; see omk_guard.sh.
  [ -f "$MODDIR/omk_guard.sh" ] && sh "$MODDIR/omk_guard.sh" boot
  # Keep app logins across a keybox change: the one-time fix for an OMK install this addon has not seen yet (OMK
  # installed after the addon, installed again, or updated to a version that has the setting). An install it was
  # already done for is left alone, whatever the user set since. See keepkeys.sh.
  [ -f "$MODDIR/keepkeys.sh" ] && sh "$MODDIR/keepkeys.sh" first boot
  # Hide StrongBox: re-resolve the chosen apps to uids and refresh the companion's scope (an app's uid can change
  # across a reinstall). No-op when the feature is unused or the companion is not installed. See strongbox.sh.
  [ -f "$MODDIR/strongbox.sh" ] && sh "$MODDIR/strongbox.sh" apply
  sleep 40
  # Re-arm once PackageManager is warm: a first-pass uid-resolution miss must not leave #4 unscoped.
  [ -f "$MODDIR/strongbox.sh" ] && sh "$MODDIR/strongbox.sh" apply
  sh "$MODDIR/status.sh"
  sleep 120
  sh "$MODDIR/status.sh"
) >/dev/null 2>&1 &
exit 0
