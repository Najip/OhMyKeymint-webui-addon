#!/system/bin/sh
# sbhide.sh - StrongBox hiding engine for the OhMyKeymint WebUI addon.
#
# Four checks Duck Detector cross-references; all four must read "no StrongBox" (or all four "yes")
# for its StrongBox section to pass. This module drives all four itself:
#   1 PackageManager feature  -> module system/ overlay (feature permissions file minus the flag)
#   2 VINTF manifest          -> module system/ overlay (blank the StrongBox-only manifest fragment)
#   3 ServiceManager service  -> stop the StrongBox KeyMint HAL after boot (killhal, from service.sh)
#   4 keystore2 getSecurityLevel -> OMK's mask_strongbox_feature flag, served by a patched (omk-sbh)
#                                  keymint binary placed in OMK's override slot /data/adb/omk/keymint
#
# Single-reboot design: everything is staged while booted, then applied by ONE reboot. The flag is
# read at OMK's boot, so check 4 is correct from the first boot with no live keystore2 restart (a
# live restart churns auth tokens and trips the Biometric-TEE probe). The overlay (1,2) can only
# mount at boot anyway, so one reboot covers all four cleanly.
#
# State lives in /data/adb/omk_control/sbhide so it survives addon updates; customize.sh calls
# `reapply` to rebuild the overlay into the new module after an update.

MODDIR=${MODPATH:-${0%/*}}
D=/data/adb/omk_control/sbhide
CONF="$D/config"
ORIG="$D/originals"
OMKCFG=/data/misc/keystore/omk/config.toml
CFGBAK="$D/omk-config.bak"   # full backup of OMK's config.toml, taken before a variant swap (seeds/keybox/targets)
OMKMOD=/data/adb/modules/oh_my_keymint
OVERRIDE=/data/adb/omk/keymint
FEAT=android.hardware.strongbox_keystore
SB_SVC=android.hardware.security.keymint.IKeyMintDevice/strongbox

mkdir -p "$D" "$ORIG"
[ -f "$CONF" ] || printf 'hide=0\nkillhal=1\noverlay=1\ntargets=\n' > "$CONF"
getc(){ sed -n "s/^$1=//p" "$CONF" 2>/dev/null | head -n1; }
setc(){ _k=$1; _v=$2
  if grep -q "^$_k=" "$CONF" 2>/dev/null; then
    _t="$CONF.t"; sed "s/^$_k=.*/$_k=$_v/" "$CONF" > "$_t" && cat "$_t" > "$CONF" && rm -f "$_t"
  else echo "$_k=$_v" >> "$CONF"; fi
}

# ---- checks 1-2: the system/ overlay --------------------------------------------------------------
# Capture pristine StrongBox files whenever they are actually visible (i.e. not already masked by our
# own live overlay), so a re-apply after an addon update does not read the blanked view and lose the
# mask. Overlay is always rebuilt from these saved originals, never from the live files.
capture_originals(){
  for _d in /vendor/etc/vintf/manifest /odm/etc/vintf/manifest /vendor/etc/vintf /odm/etc/vintf \
            /vendor/etc/permissions /vendor/etc/sysconfig /odm/etc/permissions /product/etc/permissions; do
    for _f in "$_d"/*.xml; do
      [ -f "$_f" ] || continue
      grep -qi strongbox "$_f" 2>/dev/null || continue
      _rel=${_f#/}; mkdir -p "$ORIG/${_rel%/*}"; cp -f "$_f" "$ORIG/$_rel"
    done
  done
}
# Build the check-1 overlay ONLY: blank the StrongBox FEATURE line in permission/sysconfig files. The VINTF HAL
# manifest (check 2) is NEVER touched here - masking it system-wide breaks early-boot VINTF and bootloops; check 2
# is handled per-app by the Zygisk payload. We mount the files ourselves (mount_overlay) with the right SELinux
# label, so skip_mount STAYS in place - we never rely on the manager's own module mount.
stage_overlay(){
  capture_originals
  rm -rf "$MODDIR/system"
  _made=0
  for _f in $(find "$ORIG" -type f -name '*.xml' 2>/dev/null); do
    _rel=${_f#"$ORIG"/}
    case "$_rel" in */etc/permissions/*|*/etc/sysconfig/*) ;; *) continue ;; esac   # check 1 files only, never vintf
    grep -q "$FEAT" "$_f" 2>/dev/null || continue
    mkdir -p "$MODDIR/system/${_rel%/*}"; grep -v "$FEAT" "$_f" > "$MODDIR/system/$_rel"; _made=$((_made+1))
  done
  if [ -d "$MODDIR/system" ]; then
    find "$MODDIR/system" -type f -exec chmod 0644 {} + 2>/dev/null
    chown -R 0:0 "$MODDIR/system" 2>/dev/null
  fi
  echo "$_made" > "$D/staged"
}
unstage_overlay(){
  rm -rf "$MODDIR/system"
  echo 0 > "$D/staged"
}
# Apply the check-1 overlay: bind each blanked permission file over the real one, with the ORIGINAL's SELinux label
# and owner, before system_server reads them. Only the feature permission files (never vintf). From post-fs-data, so
# system_server never sees the StrongBox feature. No-op unless Hide StrongBox and the overlay toggle are on.
mount_overlay(){
  [ "$(getc hide)" = 1 ] || return 0
  [ "$(getc overlay)" != 0 ] || return 0
  [ -d "$MODDIR/system" ] || return 0
  _bb=
  for _b in /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/magisk/busybox; do [ -x "$_b" ] && _bb="$_b"; done
  find "$MODDIR/system" -type f 2>/dev/null | while read -r _f; do
    _t="/${_f#"$MODDIR"/system/}"
    [ -f "$_t" ] || continue
    mountpoint -q "$_t" 2>/dev/null && continue
    chcon --reference="$_t" "$_f" 2>/dev/null
    chown 0:0 "$_f" 2>/dev/null; chmod 0644 "$_f" 2>/dev/null
    mount -o bind "$_f" "$_t" 2>/dev/null || { [ -n "$_bb" ] && "$_bb" mount -o bind "$_f" "$_t" 2>/dev/null; }
  done
}

# ---- check 4: OMK mask flag + patched keymint in the override slot --------------------------------
# Full backup of OMK's config.toml, so switching the OMK module between stock and the patched (omk-sbh) build
# can never lose the user's secret seeds, keybox and targets. The file lives in /data/misc (outside the module),
# so a normal reinstall keeps it; this is the safety net for the rare case where it is reset or removed.
backup_config(){ [ -s "$OMKCFG" ] && cp -f "$OMKCFG" "$CFGBAK" 2>/dev/null; return 0; }
# Restore ONLY when the live config is missing/empty (e.g. a swap wiped it); never overwrite a present config.
restore_config(){
  [ -s "$CFGBAK" ] || return 1
  [ -s "$OMKCFG" ] && return 0
  mkdir -p "${OMKCFG%/*}" 2>/dev/null
  cp -f "$CFGBAK" "$OMKCFG" 2>/dev/null && { chmod 0600 "$OMKCFG" 2>/dev/null; return 0; }
  return 1
}

set_mask(){   # $1 = true|false ; edits only the one key, backs up first, never resets the file
  [ -f "$OMKCFG" ] || return 1
  cp -f "$OMKCFG" "$OMKCFG.sbhbak"
  if grep -qE '^[[:space:]]*mask_strongbox_feature' "$OMKCFG"; then
    sed -i "s/^[[:space:]]*mask_strongbox_feature.*/mask_strongbox_feature = $1/" "$OMKCFG"
  elif grep -q '^\[main\]' "$OMKCFG"; then
    sed -i "/^\[main\]/a mask_strongbox_feature = $1" "$OMKCFG"
  else
    printf '\n[main]\nmask_strongbox_feature = %s\n' "$1" >> "$OMKCFG"
  fi
}
install_override(){   # $1 = path to the patched (omk-sbh) keymint for this OMK version
  _src=$1; [ -f "$_src" ] || return 1
  mkdir -p /data/adb/omk
  cp -f "$_src" "$OVERRIDE" && chown 0:0 "$OVERRIDE" && chmod 0755 "$OVERRIDE"
  chcon --reference="$OMKMOD/libs/arm64-v8a/keymint" "$OVERRIDE" 2>/dev/null \
    || chcon u:object_r:system_file:s0 "$OVERRIDE" 2>/dev/null
}
remove_override(){ rm -f "$OVERRIDE"; }

# ---- check 3: stop the StrongBox HAL (called from service.sh after boot) --------------------------
stop_hal(){
  for _f in /vendor/etc/init/*.rc /odm/etc/init/*.rc; do
    [ -f "$_f" ] || continue
    awk '/^service /{n=$2;p=$3; if (tolower(n) ~ /strongbox/ || tolower(p) ~ /keymint.*strongbox|strongbox.*keymint/) print n}' "$_f" 2>/dev/null
  done | sort -u | while read -r _sv; do setprop ctl.stop "$_sv" 2>/dev/null; done
  for _pp in $(ps -A -o PID,NAME 2>/dev/null | grep -i 'keymint.*strongbox\|strongbox.*keymint' | grep -v grep | awk '{print $1}'); do kill "$_pp" 2>/dev/null; done
}

# ---- status for the WebUI ------------------------------------------------------------------------
status(){
  echo "HIDE=$(getc hide)"
  echo "KILLHAL=$(getc killhal)"
  echo "OVERLAY_CFG=$(getc overlay)"
  echo "STAGED=$(cat "$D/staged" 2>/dev/null || echo 0)"
  _om=no; for _f in /vendor/etc/vintf/manifest/*.xml /odm/etc/vintf/manifest/*.xml; do
    [ -f "$_f" ] && head -c 60 "$_f" 2>/dev/null | grep -q '<manifest version="1.0" type="device" />' && _om=yes; done
  echo "OVERLAY_ACTIVE=$_om"
  [ -f "$OVERRIDE" ] && echo "OVERRIDE=yes" || echo "OVERRIDE=no"
  if grep -qE '^[[:space:]]*mask_strongbox_feature[[:space:]]*=[[:space:]]*true' "$OMKCFG" 2>/dev/null; then echo "MASKFLAG=yes"; else echo "MASKFLAG=no"; fi
  pm list features 2>/dev/null | grep -qi "feature:$FEAT" && echo "CHECK_PM=yes" || echo "CHECK_PM=no"
  _v=no; for _f in /vendor/etc/vintf/manifest/*.xml /odm/etc/vintf/manifest/*.xml /vendor/etc/vintf/*.xml; do
    [ -f "$_f" ] && grep -qi strongbox "$_f" 2>/dev/null && _v=yes; done
  echo "CHECK_VINTF=$_v"
  _sc=$(service check "$SB_SVC" 2>/dev/null); case "$_sc" in *": found"*) echo "CHECK_SVC=yes";; *": not found"*) echo "CHECK_SVC=no";; *) echo "CHECK_SVC=?";; esac
  # Check 2 (VINTF) is hidden per-app by the Zygisk payload, for the apps in targets=. Report whether the .so is
  # present for this ABI, whether a Zygisk implementation is active, and the current target list.
  _abi=$(getprop ro.product.cpu.abi)
  [ -f "$MODDIR/zygisk/$_abi.so" ] && echo "SO=yes" || echo "SO=no"
  _zy=no
  for _m in zygisksu rezygisk neozygisk; do [ -d "/data/adb/modules/$_m" ] && [ ! -e "/data/adb/modules/$_m/disable" ] && _zy=yes; done
  getprop 2>/dev/null | grep -qi zygisk && _zy=yes
  echo "ZYGISK=$_zy"
  echo "TARGETS=$(getc targets)"
  [ -s "$CFGBAK" ] && echo "CFGBAK=yes" || echo "CFGBAK=no"
  # Does this device have StrongBox hardware AT ALL (regardless of whether it is currently hidden)?
  # Live checks catch it when nothing is hidden; the captured originals catch it when it already is.
  # If both say no, the device has no StrongBox - the Hide feature is pointless and stock OMK is fine.
  _hs=no
  [ "$_v" = yes ] && _hs=yes
  case "$_sc" in *": found"*) _hs=yes;; esac
  [ "$_hs" = no ] && pm list features 2>/dev/null | grep -qi "feature:$FEAT" && _hs=yes
  [ "$_hs" = no ] && [ -n "$(find "$ORIG" -type f -name '*.xml' 2>/dev/null | head -n1)" ] && _hs=yes
  echo "HAS_STRONGBOX=$_hs"
}

case "$1" in
  apply)   # $2 = optional path to the patched keymint to place in the override slot
    backup_config
    setc hide 1
    [ "$(getc overlay)" != 0 ] && stage_overlay
    [ -n "$2" ] && install_override "$2"
    set_mask true
    echo "applied (reboot to take effect)"
    ;;
  revert)
    backup_config
    setc hide 0
    unstage_overlay
    remove_override
    set_mask false
    echo "reverted (reboot to take effect)"
    ;;
  reapply)  # from customize.sh on (re)install: rebuild the overlay into the new module if hide is on
    [ "$(getc hide)" = 1 ] || exit 0
    [ "$(getc overlay)" != 0 ] && stage_overlay
    set_mask true 2>/dev/null
    ;;
  killhal)  # from service.sh after boot
    [ "$(getc hide)" = 1 ] && [ "$(getc killhal)" != 0 ] && stop_hal
    ;;
  mount-overlay) mount_overlay ;;   # from post-fs-data, before system_server reads the feature files (check 1)
  set) setc "$2" "$(printf '%s' "$3" | tr -cd '01')" ;;
  targets)    getc targets ;;
  settargets) setc targets "$(printf '%s' "$2" | tr -cd 'A-Za-z0-9._,')" ;;
  backup-config)  backup_config && echo "backed up" ;;
  restore-config) restore_config && echo "restored" || echo "no restore needed" ;;
  status) status ;;
  *) echo "usage: sbhide.sh apply [keymint]|revert|reapply|killhal|mount-overlay|set K V|targets|settargets CSV|backup-config|restore-config|status"; exit 2 ;;
esac
exit 0
