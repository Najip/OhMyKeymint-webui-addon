#!/system/bin/sh
# System-side StrongBox hides for the OMK addon:
#   check 1 - mask the StrongBox feature XML so PackageManager stops reporting the feature
#   check 3 - stop the StrongBox KeyMint HAL so ServiceManager no longer lists it
# Check 2 is the kernel helper (sbhide_lkm.sh); check 4 is the keystore2 companion (sbhide_ks2).
#
# Both levers here are GLOBAL on this device, unlike #2/#4: masking the feature XML and stopping the
# HAL take StrongBox away from every app, not only the chosen ones. TEE attestation is untouched.
# #1 only takes effect from the next boot, because PackageManager caches the feature list at boot and
# the mask is a bind mount applied in post-fs-data; it is likewise removed only by a reboot. #3 is live
# and reversible (starthal). Nothing is written to /vendor; masks are bind mounts over the real files.
#
#   masks     bind-mount a filtered copy over each StrongBox permission XML   (#1, from post-fs-data)
#   killhal   stop the StrongBox KeyMint HAL                                  (#3, after boot)
#   starthal  start it again
#   status    print SYS_PM / SYS_SVC
# No-op under the test fixtures (OMK_TEST_ADB set).

STATE="${OMK_TEST_SYSDIR:-/data/adb/omk_control/sbhide_sys}"
FAKE="$STATE/fake"
MARKS="$STATE/mounts.list"
FEAT=android.hardware.strongbox_keystore
SB_SVC=android.hardware.security.keymint.IKeyMintDevice/strongbox

discover_perms() {
  for d in /vendor/etc/permissions /vendor/etc/sysconfig /odm/etc/permissions /product/etc/permissions; do
    for f in "$d"/*.xml; do [ -f "$f" ] && grep -q "$FEAT" "$f" 2>/dev/null && echo "$f"; done
  done
}
discover_services() {
  for f in /vendor/etc/init/*.rc /odm/etc/init/*.rc; do
    [ -f "$f" ] || continue
    awk '/^service /{n=$2;p=$3; if (tolower(n) ~ /strongbox/ || tolower(p) ~ /keymint.*strongbox|strongbox.*keymint/) print n}' "$f" 2>/dev/null
  done
}

do_masks() {
  rm -rf "$FAKE"; mkdir -p "$FAKE"; : > "$MARKS"
  i=0
  for f in $(discover_perms); do
    i=$((i + 1)); o="$FAKE/perm_$i.xml"
    grep -v "$FEAT" "$f" > "$o" 2>/dev/null
    ctx=$(ls -Zd "$f" 2>/dev/null | awk '{print $1}')
    case "$ctx" in u:object_r:*) chcon "$ctx" "$o" 2>/dev/null ;; esac
    chmod 0644 "$o" 2>/dev/null
    mount -o bind "$o" "$f" 2>/dev/null && echo "$f" >> "$MARKS"
  done
}
do_killhal()  { for s in $(discover_services | sort -u); do setprop ctl.stop  "$s" 2>/dev/null; done; }
do_starthal() { for s in $(discover_services | sort -u); do setprop ctl.start "$s" 2>/dev/null; done; }
do_status() {
  pmf=$(pm list features 2>/dev/null | grep -i "feature:$FEAT")
  echo "SYS_PM=$([ -n "$pmf" ] && echo present || echo absent)"
  sc=$(service check "$SB_SVC" 2>/dev/null)
  case "$sc" in *": found"*) echo "SYS_SVC=present" ;; *": not found"*) echo "SYS_SVC=absent" ;; *) echo "SYS_SVC=unknown" ;; esac
}

case "$1" in
  masks)    [ -n "$OMK_TEST_ADB" ] && exit 0; mkdir -p "$STATE"; do_masks ;;
  killhal)  [ -n "$OMK_TEST_ADB" ] && exit 0; do_killhal ;;
  starthal) [ -n "$OMK_TEST_ADB" ] && exit 0; do_starthal ;;
  status)   [ -n "$OMK_TEST_ADB" ] && { echo "SYS_PM=test"; echo "SYS_SVC=test"; exit 0; }; do_status ;;
  *) echo "usage: sbhide_sys.sh masks|killhal|starthal|status" >&2; exit 2 ;;
esac
exit 0
