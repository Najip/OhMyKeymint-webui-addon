#!/system/bin/sh
# Backend for the Hide StrongBox control.
#
# The hiding itself is done by a separate keystore2 companion module (id sbhide_ks2). This script is how
# the WebUI tells that companion which apps to hide StrongBox from. The chosen apps are kept here as
# package names, because an app keeps its package name across a reinstall but its uid can change; their
# uids are resolved and written to the companion's scope file whenever the list changes and again at boot.
# The companion reads that file live, so a change takes effect without a reboot.
#
#   status      prints SB_COMPANION / SB_ON / SB_TARGETS / SB_SCOPE
#   get         prints SB_TARGETS=
#   set CSV     store the chosen packages (comma-separated, or the word "all"), write the scope, then status
#   off         clear the list and the scope (hiding off)
#   apply       re-resolve the stored packages and rewrite the scope (called at boot and after a change)
#
# SB_COMPANION: installed | disabled | pending | absent   (the sbhide_ks2 module)
# SB_ON:        1 when the companion is installed and the scope is not empty, else 0
# SB_TARGETS:   the chosen packages, comma-separated
# SB_SCOPE:     what is written to the companion right now (uids, or the word "all")

ADB="${OMK_TEST_ADB:-/data/adb}"
HOME_DIR="$ADB/omk_control"
TARGETS="$HOME_DIR/strongbox_targets"
SBID="sbhide_ks2"
SBDIR="${OMK_TEST_SBDIR:-/data/misc/keystore/sbhide}"
SCOPE="$SBDIR/hide_strongbox"
KS_UID=1017

mkdir -p "$HOME_DIR" 2>/dev/null

SELF_DIR="${0%/*}"
LKM="$SELF_DIR/sbhide_lkm.sh"
SYS="$SELF_DIR/sbhide_sys.sh"

# Run the bundled kernel helper (check 2 / VINTF). No-op under the test fixtures and when absent.
lkm() {
  [ -n "$OMK_TEST_ADB" ] && return 0
  [ -f "$LKM" ] || return 0
  sh "$LKM" "$@" >/dev/null 2>&1
}

# Run the system-side helper (check 1 feature mask / check 3 HAL stop). Same guards.
sys() {
  [ -n "$OMK_TEST_ADB" ] && return 0
  [ -f "$SYS" ] || return 0
  sh "$SYS" "$@" >/dev/null 2>&1
}

# Resolve the chosen packages to uids (or the word "all"), independent of the companion.
target_uids() {
  _tu=""
  for _p in $(read_targets); do
    if [ "$_p" = all ]; then echo all; return; fi
    _r=$(uid_of "$_p"); [ -n "$_r" ] && _tu="$_tu $_r"
  done
  printf '%s' "$_tu" | sed 's/^ *//;s/ *$//'
}

# installed | disabled | pending | absent
companion() {
  _live="$ADB/modules/$SBID"; _pend="$ADB/modules_update/$SBID"
  if [ -f "$_pend/module.prop" ]; then echo pending; return; fi
  if [ -f "$_live/module.prop" ] && [ ! -f "$_live/remove" ]; then
    [ -f "$_live/disable" ] && echo disabled || echo installed
    return
  fi
  echo absent
}

# a package's uid (root): owner of its data dir, else dumpsys. Prints nothing if it cannot be resolved.
uid_of() {
  if [ -n "$OMK_TEST_UIDS" ] && [ -f "$OMK_TEST_UIDS" ]; then
    sed -n "s/^$1 //p" "$OMK_TEST_UIDS" 2>/dev/null | head -n 1
    return
  fi
  _u=$(stat -c %u "/data/data/$1" 2>/dev/null)
  case "$_u" in ''|*[!0-9]*) _u="" ;; esac
  [ -z "$_u" ] && _u=$(dumpsys package "$1" 2>/dev/null | sed -n 's/.*userId=\([0-9][0-9]*\).*/\1/p' | head -n 1)
  printf '%s' "$_u"
}

read_targets() { [ -f "$TARGETS" ] && grep -v '^[[:space:]]*$' "$TARGETS" 2>/dev/null; }

# Does this device really have StrongBox? Survives our own hide: the package feature first, then the StrongBox
# permission XML, which is still on disk even when the feature is spoofed off. OMK_TEST_SBHW overrides it in tests.
sb_hw() {
  [ -n "$OMK_TEST_SBHW" ] && { echo "$OMK_TEST_SBHW"; return; }
  case "$(pm has-feature android.hardware.strongbox_keystore 2>/dev/null || cmd package has-feature android.hardware.strongbox_keystore 2>/dev/null)" in
    *true*) echo 1; return ;;
  esac
  if ls /vendor/etc/permissions /system/etc/permissions /odm/etc/permissions 2>/dev/null | grep -qi strongbox; then echo 1; else echo 0; fi
}

# write the companion scope file from the stored packages; removes it when the list resolves to nothing.
write_scope() {
  [ "$(companion)" = absent ] && return 1
  mkdir -p "$SBDIR" 2>/dev/null
  chown "$KS_UID:$KS_UID" "$SBDIR" 2>/dev/null
  chmod 0771 "$SBDIR" 2>/dev/null
  # No targets at all -> feature off -> clear the scope.
  if ! { [ -s "$TARGETS" ] && grep -q '[^[:space:]]' "$TARGETS" 2>/dev/null; }; then
    rm -f "$SCOPE" 2>/dev/null; return 0
  fi
  _uids=""
  for _p in $(read_targets); do
    if [ "$_p" = all ]; then _uids=all; break; fi
    _r=$(uid_of "$_p"); [ -n "$_r" ] && _uids="$_uids $_r"
  done
  _uids=$(printf '%s' "$_uids" | sed 's/^ *//;s/ *$//')
  # Targets exist but none resolved yet (early boot before PackageManager is warm): keep the current
  # scope rather than wiping it. A later apply rewrites it once the uids resolve. This is what kept
  # Keystore2 flipping back to true after a reboot.
  [ -z "$_uids" ] && return 0
  printf '%s\n' "$_uids" > "$SCOPE"
  chown "$KS_UID:$KS_UID" "$SCOPE" 2>/dev/null
  chmod 0644 "$SCOPE" 2>/dev/null
  chcon u:object_r:system_file:s0 "$SCOPE" 2>/dev/null
  return 0
}

case "$1" in
  status)
    _comp=$(companion)
    _scope=$(cat "$SCOPE" 2>/dev/null | tr '\n' ' ' | sed 's/  */ /g;s/^ *//;s/ *$//')
    _tgt=$(read_targets | tr '\n' ',' | sed 's/,$//')
    _on=0; [ -n "$_scope" ] && [ "$_comp" = installed ] && _on=1
    echo "SB_COMPANION=$_comp"
    echo "SB_ON=$_on"
    echo "SB_TARGETS=$_tgt"
    echo "SB_SCOPE=$_scope"
    echo "SB_HW=$(sb_hw)"
    [ -z "$OMK_TEST_ADB" ] && [ -f "$LKM" ] && sh "$LKM" status 2>/dev/null
    ;;
  get)
    echo "SB_TARGETS=$(read_targets | tr '\n' ',' | sed 's/,$//')"
    ;;
  set)
    printf '%s\n' "$2" | tr ',' '\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | grep -v '^$' | sort -u > "$TARGETS.tmp" 2>/dev/null
    mv -f "$TARGETS.tmp" "$TARGETS" 2>/dev/null
    write_scope
    lkm load "$(target_uids)"
    # check 3 (ServiceManager) is now per-app via the sbkm LKM loaded above (no global HAL stop)
    echo "SB_RESULT=set"
    sh "$0" status
    ;;
  off|clear)
    rm -f "$TARGETS" "$SCOPE" 2>/dev/null
    lkm unload
    sys starthal
    echo "SB_RESULT=off"
    ;;
  apply)
    _ok=0; write_scope && _ok=1
    lkm load "$(target_uids)"
    # check 3 (ServiceManager) is now per-app via the sbkm LKM loaded above (no global HAL stop)
    if [ "$_ok" = 1 ]; then echo "SB_RESULT=applied"; else echo "SB_RESULT=nocompanion"; fi
    ;;
  checks)
    # Report the four StrongBox signals Duck cross-checks, and WHERE StrongBox is declared so a system-wide
    # hide can target exactly those files/services. present = still visible; absent = gone; hidden = present
    # but masked to scoped apps (keystore2). 1 PackageManager, 2 VINTF, 3 ServiceManager, 4 keystore2 level.
    _c1=absent
    case "$(pm has-feature android.hardware.strongbox_keystore 2>/dev/null || cmd package has-feature android.hardware.strongbox_keystore 2>/dev/null)" in
      *true*) _c1=present ;;
    esac
    _c1src=$(grep -rl -i strongbox /vendor/etc/permissions /system/etc/permissions /odm/etc/permissions /product/etc/permissions 2>/dev/null | tr '\n' ',' | sed 's/,$//')
    [ "$_c1" = absent ] && [ -n "$_c1src" ] && _c1=present
    _c2=absent; _c2files=""
    for _d in /vendor/etc/vintf /odm/etc/vintf /system/etc/vintf /vendor/etc/vintf/manifest /odm/etc/vintf/manifest; do
      for _f in "$_d"/*.xml; do
        [ -f "$_f" ] || continue
        grep -qi strongbox "$_f" 2>/dev/null && { _c2=present; _c2files="$_c2files,$_f"; }
      done
    done
    _c2files=$(printf '%s' "$_c2files" | sed 's/^,//')
    # The kernel helper leaves the fragments on disk (root still sees them) but hides them from the
    # scoped apps, so report hidden when it is loaded and apps are chosen.
    if [ -z "$OMK_TEST_ADB" ] && [ -f "$LKM" ] && sh "$LKM" status 2>/dev/null | grep -q '^LKM_STATE=loaded'; then
      [ -s "$TARGETS" ] && _c2=hidden
    fi
    _c3=absent; _c3svc=""
    _svc=$( (service list 2>/dev/null; lshal 2>/dev/null) | grep -iE 'keymint.*strongbox|strongbox.*keymint|IKeyMintDevice/strongbox' | head -n 1 )
    [ -n "$_svc" ] && { _c3=present; _c3svc=$(printf '%s' "$_svc" | sed 's/^[[:space:]]*//' | cut -c1-80); }
    _c4=present
    _comp=$(companion); _scope=$(cat "$SCOPE" 2>/dev/null | tr '\n' ' ' | sed 's/  */ /g;s/^ *//;s/ *$//')
    [ "$_comp" = installed ] && [ -n "$_scope" ] && _c4=hidden
    echo "SBCHK1=$_c1"
    echo "SBCHK2=$_c2"
    echo "SBCHK3=$_c3"
    echo "SBCHK4=$_c4"
    echo "SBCHK1_SRC=$_c1src"
    echo "SBCHK2_FILES=$_c2files"
    echo "SBCHK3_SVC=$_c3svc"
    ;;
  *)
    echo "usage: strongbox.sh status|get|set CSV|off|apply" >&2
    exit 2
    ;;
esac
exit 0
