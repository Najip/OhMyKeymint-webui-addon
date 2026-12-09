#!/system/bin/sh
# Load/unload the bundled StrongBox kernel helpers, scoped to the chosen apps.
#
# Two per-app kernel modules, both scoped by app-id so ONLY the chosen apps
# (e.g. the detector) lose StrongBox; the rest of the system keeps a real HAL:
#   sbhide_vintf  check 2 (VINTF)         - hides the vintf fragments from getdents
#   sbhide_sbkm   check 3 (ServiceManager) + check 1 (PackageManager feature)
#                 - flips the StrongBox name in the app's own binder requests
#
# This replaces the old global "killhal" (stopping the StrongBox HAL for the
# whole device), which collapsed Play Integrity to BASIC. Nothing global here.
#
# CI builds one object per module per GKI KMI:
#   lkm/ko/<kmi>.ko        = sbhide_vintf   (kept name for compatibility)
#   lkm/ko/<kmi>.sbkm.ko   = sbhide_sbkm
# and bundles lkmloader (maxsteeel), which patches vermagic and resolves kernel
# symbols from /proc/kallsyms at load so a generic GKI build loads on an OEM
# kernel.
#
#   kmi            print the detected KMI (e.g. android14-6.1)
#   load "UIDS"    (re)load both helpers scoped to these uids ("all" or a list)
#   unload         remove both helpers
#   status         print LKM_KMI / LKM_STATE / LKM_KO (vintf) and LKM_SBKM_STATE
#
# All actions are a no-op under the test fixtures (OMK_TEST_ADB set).

MODDIR="${0%/*}"
KODIR="$MODDIR/lkm/ko"
LOADER="$MODDIR/lkm/lkmloader"

detect_kmi() {
  _r=$(uname -r)
  _ver=$(printf '%s' "$_r" | grep -oE '^[0-9]+\.[0-9]+' | head -n 1)
  _and=$(printf '%s' "$_r" | grep -oE 'android[0-9]+' | head -n 1)
  [ -n "$_ver" ] && [ -n "$_and" ] && printf '%s-%s' "$_and" "$_ver"
}

loaded() { grep -q "^$1 " /proc/modules 2>/dev/null; }

# a uid list ("all", or space/comma separated) -> app-ids csv for the module param
appids_from_uids() {
  _out=""
  for _u in $(printf '%s' "$1" | tr ', ' '  '); do
    [ "$_u" = all ] && { printf 'all'; return; }
    case "$_u" in ''|*[!0-9]*) continue ;; esac
    _out="$_out,$(( _u % 100000 ))"
  done
  printf '%s' "$_out" | sed 's/^,//'
}

# load_one MODNAME KO APPIDS -> echoes a state word
load_one() {
  _mn="$1"; _ko="$2"; _ap="$3"
  [ -f "$_ko" ] || { echo "no-ko"; return; }
  loaded "$_mn" && rmmod "$_mn" 2>/dev/null
  if [ -x "$LOADER" ] && "$LOADER" "$_ko" appids="$_ap" >/dev/null 2>&1 && loaded "$_mn"; then
    echo loaded
  elif insmod "$_ko" appids="$_ap" 2>/dev/null && loaded "$_mn"; then
    echo loaded-insmod
  else
    echo load-failed
  fi
}

case "$1" in
  kmi)
    detect_kmi
    ;;
  load)
    [ -n "$OMK_TEST_ADB" ] && { echo "LKM_STATE=test-skip"; echo "LKM_SBKM_STATE=test-skip"; exit 0; }
    _kmi=$(detect_kmi)
    _appids=$(appids_from_uids "$2")
    [ -z "$_appids" ] && _appids=10497
    [ -f "$LOADER" ] && chmod 0755 "$LOADER" 2>/dev/null
    if [ -z "$_kmi" ]; then
      echo "LKM_KO=$KODIR/unknown.ko"; echo "LKM_STATE=no-kmi"; echo "LKM_SBKM_STATE=no-kmi"; exit 0
    fi
    echo "LKM_STATE=$(load_one sbhide_vintf "$KODIR/$_kmi.ko" "$_appids")"
    echo "LKM_SBKM_STATE=$(load_one sbhide_sbkm "$KODIR/$_kmi.sbkm.ko" "$_appids")"
    ;;
  unload)
    [ -n "$OMK_TEST_ADB" ] && { echo "LKM_STATE=test-skip"; echo "LKM_SBKM_STATE=test-skip"; exit 0; }
    rmmod sbhide_sbkm 2>/dev/null
    rmmod sbhide_vintf 2>/dev/null
    loaded sbhide_vintf && echo "LKM_STATE=still-loaded" || echo "LKM_STATE=unloaded"
    loaded sbhide_sbkm && echo "LKM_SBKM_STATE=still-loaded" || echo "LKM_SBKM_STATE=unloaded"
    ;;
  status)
    echo "LKM_KMI=$(detect_kmi)"
    if [ -n "$OMK_TEST_ADB" ]; then echo "LKM_STATE=test"; echo "LKM_SBKM_STATE=test"; exit 0; fi
    _kmi=$(detect_kmi)
    echo "LKM_KO=$KODIR/$_kmi.ko"
    loaded sbhide_vintf && echo "LKM_STATE=loaded" || echo "LKM_STATE=off"
    loaded sbhide_sbkm && echo "LKM_SBKM_STATE=loaded" || echo "LKM_SBKM_STATE=off"
    ;;
  *)
    echo "usage: sbhide_lkm.sh kmi|load UIDS|unload|status" >&2
    exit 2
    ;;
esac
exit 0
