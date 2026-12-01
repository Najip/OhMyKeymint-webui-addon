#!/system/bin/sh
# Boot: (1) refresh the status shown in the module manager once OMK has had time to start,
# (2) start the small monitor that adds newly installed apps to the target list (autotarget.sh,
# switched on/off in the Targets tab). The module has no mounts and no native code.
MODDIR="${0%/*}"
[ -f "$MODDIR/autotarget.sh" ] && sh "$MODDIR/autotarget.sh" start >/dev/null 2>&1
(
  until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 5; done
  sleep 40
  sh "$MODDIR/status.sh"
  sleep 120
  sh "$MODDIR/status.sh"
) >/dev/null 2>&1 &
exit 0
