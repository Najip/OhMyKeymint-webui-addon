#!/system/bin/sh
# Boot: refresh the status shown in the module manager once OMK has had time to start.
# Nothing else runs here; the module has no mounts and no native code.
MODDIR="${0%/*}"
(
  until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 5; done
  sleep 40
  sh "$MODDIR/status.sh"
  sleep 120
  sh "$MODDIR/status.sh"
) >/dev/null 2>&1 &
exit 0
