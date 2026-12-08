#!/system/bin/sh
# Load/unload the bundled StrongBox VINTF kernel helper for check 2 (VINTF).
#
# CI builds one .ko per GKI KMI into lkm/ko/<kmi>.ko and bundles lkmloader
# (maxsteeel) at lkm/lkmloader. This script detects the device KMI, picks the
# matching .ko and loads it via lkmloader, which patches vermagic and resolves
# kernel symbols from /proc/kallsyms at load so a generic GKI build loads on an
# OEM kernel. The helper is scoped to the chosen apps (by app-id), so only those
# apps lose the StrongBox VINTF fragments from directory listings.
#
#   kmi            print the detected KMI (e.g. android14-6.1)
#   load "UIDS"    (re)load the helper scoped to these uids ("all" or a list)
#   unload         remove the helper
#   status         print LKM_KMI / LKM_STATE / LKM_KO
#
# All actions are a no-op under the test fixtures (OMK_TEST_ADB set).

MODDIR="${0%/*}"
KODIR="$MODDIR/lkm/ko"
LOADER="$MODDIR/lkm/lkmloader"
MODNAME="sbhide_vintf"

detect_kmi() {
  _r=$(uname -r)
  _ver=$(printf '%s' "$_r" | grep -oE '^[0-9]+\.[0-9]+' | head -n 1)
  _and=$(printf '%s' "$_r" | grep -oE 'android[0-9]+' | head -n 1)
  [ -n "$_ver" ] && [ -n "$_and" ] && printf '%s-%s' "$_and" "$_ver"
}

loaded() { grep -q "^$MODNAME " /proc/modules 2>/dev/null; }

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

case "$1" in
  kmi)
    detect_kmi
    ;;
  load)
    [ -n "$OMK_TEST_ADB" ] && { echo "LKM_STATE=test-skip"; exit 0; }
    _kmi=$(detect_kmi)
    _ko="$KODIR/$_kmi.ko"
    _appids=$(appids_from_uids "$2")
    [ -z "$_appids" ] && _appids=10497
    if [ -z "$_kmi" ] || [ ! -f "$_ko" ]; then
      echo "LKM_KO=$_ko"
      echo "LKM_STATE=no-ko-for-${_kmi:-unknown}"
      exit 0
    fi
    loaded && rmmod "$MODNAME" 2>/dev/null
    [ -f "$LOADER" ] && chmod 0755 "$LOADER" 2>/dev/null
    if [ -x "$LOADER" ] && "$LOADER" "$_ko" appids="$_appids" >/dev/null 2>&1 && loaded; then
      echo "LKM_STATE=loaded"
    elif insmod "$_ko" appids="$_appids" 2>/dev/null && loaded; then
      echo "LKM_STATE=loaded-insmod"
    else
      echo "LKM_STATE=load-failed"
    fi
    ;;
  unload)
    [ -n "$OMK_TEST_ADB" ] && { echo "LKM_STATE=test-skip"; exit 0; }
    rmmod "$MODNAME" 2>/dev/null
    loaded && echo "LKM_STATE=still-loaded" || echo "LKM_STATE=unloaded"
    ;;
  status)
    echo "LKM_KMI=$(detect_kmi)"
    if [ -n "$OMK_TEST_ADB" ]; then echo "LKM_STATE=test"; exit 0; fi
    _kmi=$(detect_kmi)
    echo "LKM_KO=$KODIR/$_kmi.ko"
    loaded && echo "LKM_STATE=loaded" || echo "LKM_STATE=off"
    ;;
  *)
    echo "usage: sbhide_lkm.sh kmi|load UIDS|unload|status" >&2
    exit 2
    ;;
esac
exit 0
