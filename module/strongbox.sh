#!/system/bin/sh
# strongbox.sh - StrongBox hide engine for the OMK WebUI addon.
#
# Mapped to Duck Detector's four StrongBox checks:
#   checks 1-3 (PackageManager feature, VINTF manifest, ServiceManager registration):
#       the sbhide overlay MODULE (id=sbhide_test), installed/removed by this script. It is a standalone
#       KernelSU-mounted module so the manager mounts its blanked /vendor files with the CORRECT SELinux
#       context. A manual bind-mount gets the context wrong and early-boot readers bootloop - so this
#       script never mounts anything itself; it only hands the zip to the manager's installer.
#   check 4 (keystore2 getSecurityLevel STRONGBOX):
#       the patched OMK (omk-sbh) with mask_strongbox_feature=true. This script only flips that flag in
#       OMK's config.toml; obtaining/installing omk-sbh itself is selfupdate.sh sbh-fetch/sbh-install.
#
# Reboot: installing (or removing) the overlay needs ONE reboot, because the manager mounts/unmounts a
# module overlay only at boot. enable/disable therefore change everything for that same boot (the mask is written
# but OMK is not restarted), so the four checks always flip together. Only "mask on|off" (Advanced) applies live.
#
# Commands: quick | status | report | mask on|off | overlay-install | overlay-remove | enable | disable | ack
#   quick is the cheap part of status (two file checks, no pm/service/keystore2 calls): the Health check uses it on
#   every WebUI opening and asks for the full status only while the hide is in use.
# Output is KEY=VAL lines the WebUI parses, except report (writes a .txt and prints its path).

MODDIR=${0%/*}
CFG=${OMK_TEST_CFG:-/data/misc/keystore/omk/config.toml}
[ -d "$CFG" ] && CFG="$CFG/config.toml"   # the other scripts pass the folder in OMK_TEST_CFG
MODS=${OMK_TEST_MODS:-${OMK_TEST_ADB:-/data/adb}/modules}
HOME_DIR=${OMK_TEST_HOME:-${OMK_TEST_ADB:-/data/adb}/omk_control}
CFGBAK="$HOME_DIR/omk-config.bak"   # full backup of OMK's config.toml, taken before an omk-sbh swap (seeds/keybox/targets)
SBCFG=${OMK_TEST_SBCFG:-/data/adb/sbhide/config}   # the headless overlay's own knobs: killhal (check 3), omkredetect
OVZIP="$MODDIR/strongbox/sbhide-overlay-v0.0.1.zip"
PROBE="$MODDIR/strongbox/probe.sh"
OVID=sbhide_test
OVDIR="$MODS/$OVID"
OMKMOD=${OMK_TEST_OMKMOD:-${OMK_TEST_ADB:-/data/adb}/modules/oh_my_keymint}   # the OMK module tree, used only to tell stock OMK from omk-sbh
OMKPEND=${OMK_TEST_OMKPEND:-${OMK_TEST_ADB:-/data/adb}/modules_update/oh_my_keymint}   # an OMK update waiting for the next boot
ORIGS=${OMK_TEST_ORIGS:-/data/adb/sbhide/originals}   # the overlay's copies of the real StrongBox files (non-empty = this device has StrongBox)
KS2SVC=android.system.keystore2.IKeystoreService/default
SBACK="$HOME_DIR/strongbox_ack"   # the risk notice was read and accepted once in the WebUI (kept across updates)
FEAT=android.hardware.strongbox_keystore
SB_SVC=android.hardware.security.keymint.IKeyMintDevice/strongbox
SUS=ksu_susfs; command -v ksu_susfs >/dev/null 2>&1 || SUS=/data/adb/ksu/bin/ksu_susfs

# --- the root manager's own module installer (never a manual mount) ---
manager() {
  for k in /data/adb/ksu/bin/ksud /data/adb/ksud $(command -v ksud 2>/dev/null); do
    [ -x "$k" ] && { echo "$k module install"; return; }
  done
  for a in /data/adb/ap/bin/apd /data/adb/apd $(command -v apd 2>/dev/null); do
    [ -x "$a" ] && { echo "$a module install"; return; }
  done
  command -v magisk >/dev/null 2>&1 && echo "magisk --install-module"
}

# The headless overlay module's own config knobs (killhal = stop the StrongBox HAL for check 3; omkredetect = nudge
# OMK to re-detect after boot). The overlay reads these at boot; the addon is the only thing that writes them.
sb_get() { [ -f "$SBCFG" ] && sed -n "s/^$1=//p" "$SBCFG" 2>/dev/null | head -n1; }
sb_set() {
  v=$(printf '%s' "$2" | tr -cd '01'); [ -n "$v" ] || return 1
  mkdir -p "${SBCFG%/*}" 2>/dev/null; [ -f "$SBCFG" ] || : > "$SBCFG"
  if grep -q "^$1=" "$SBCFG" 2>/dev/null; then
    t="$SBCFG.t"; sed "s/^$1=.*/$1=$v/" "$SBCFG" > "$t" && cat "$t" > "$SBCFG" && rm -f "$t"
  else echo "$1=$v" >> "$SBCFG"; fi
}
overlay_present() { [ -f "$OVDIR/module.prop" ] && [ ! -e "$OVDIR/remove" ] && [ ! -e "$OVDIR/disable" ]; }

# Check 4, asked the way Duck asks it: IKeystoreService.getSecurityLevel (transaction 1); 1 = TEE, 2 = STRONGBOX.
# A level comes back as a binder object (type word 73682a85); a phone without StrongBox - or one where OMK's mask
# is honoured - answers a service-specific exception (fffffff8) with HARDWARE_TYPE_UNAVAILABLE (-68). Same parsing
# as strongbox/probe.sh v3 (tab fix included). The TEE level is the control: if it does not come back as a level,
# the method is not working here and we say unknown rather than guess. One binder call each, milliseconds.
ks2_ask() {
  r=$(service call "$KS2SVC" 1 i32 "$1" 2>&1 | tr '\n' ' ')
  w=$(printf '%s' "$r" | sed "s/Result: Parcel(//; s/'[^']*'//g; s/0x[0-9a-fA-F]*://g; s/)//g" | tr '\t' ' ' | tr -s ' ' | sed 's/^ //')
  case "${w%% *}" in
    00000000) case "$w" in *73682a85*|*73622a85*|*77682a85*) echo interface ;; *) echo other ;; esac ;;
    fffffff8) echo unavailable ;;
    *) echo other ;;
  esac
}
# yes = keystore2 still hands out a StrongBox level (check 4 visible); hidden = it has none; unknown = cannot tell
ks2_state() {
  [ "$(ks2_ask 1)" = interface ] || { echo unknown; return; }
  case "$(ks2_ask 2)" in interface) echo yes ;; unavailable) echo hidden ;; *) echo unknown ;; esac
}

# Which OMK is installed: the patched omk-sbh (honours the mask, so check 4 hides) or stock OMK (ignores the flag)?
# They are metadata-identical, so, in order: a build marker the omk-sbh build stamps into the module; then BEHAVIOUR -
# with the mask on and check 4 really observed (keystore2 asked, not the flag), hidden on a device that has StrongBox
# means the mask is honoured (sbh), still visible means the flag is set but not honoured ("pending": stock OMK, or
# omk-sbh not booted yet); then the one log line only the patched build writes. Unconfirmable -> "unknown", a soft
# note, never a failure.   $1 = mask state   $2 = check 4 (yes|hidden|unknown)   $3 = where $2 came from (probe|flag)
sb_variant() {
  [ -f "$OMKMOD/omk-sbh" ] && { echo sbh; return; }
  if [ "$1" = on ] && [ "$3" = probe ]; then
    case "$2" in
      hidden) [ -n "$(ls -A "$ORIGS" 2>/dev/null)" ] && { echo sbh; return; } ;;
      yes) echo pending; return ;;
    esac
  fi
  # The log scan is the expensive last resort (logcat -d dumps the whole buffer): only with the mask on, where the
  # answer matters. With the mask off there is nothing to tell apart.
  [ "$1" = on ] || { echo unknown; return; }
  for f in /data/adb/omk/*.log /data/misc/keystore/omk/*.log /data/misc/keystore/omk/data/*.log; do
    [ -f "$f" ] && grep -qi 'strongbox feature mask' "$f" 2>/dev/null && { echo sbh; return; }
  done
  logcat -d 2>/dev/null | grep -qi 'strongbox feature mask' && { echo sbh; return; }
  echo unknown
}

# mask_strongbox_feature in OMK's config.toml: on|off|unset
mask_state() {
  [ -r "$CFG" ] || { echo unset; return; }
  v=$(grep -E '^[[:space:]]*mask_strongbox_feature' "$CFG" 2>/dev/null | head -n1 | sed 's/.*=[[:space:]]*//; s/[[:space:]].*//')
  case "$v" in true) echo on ;; false) echo off ;; *) echo unset ;; esac
}

# Full backup of OMK's config.toml, so swapping the OMK module between stock and the patched omk-sbh build can never
# lose the user's secret seeds, keybox and targets. config.toml lives in /data/misc (outside the module), so a normal
# swap keeps it; this is the safety net for the rare case where a variant swap resets or removes it.
backup_config() { [ -s "$CFG" ] && { mkdir -p "$HOME_DIR" 2>/dev/null; cp -f "$CFG" "$CFGBAK" 2>/dev/null; }; return 0; }
# Restore ONLY when the live config is missing/empty (e.g. a swap wiped it); never overwrite a config that is present.
restore_config() {
  [ -s "$CFGBAK" ] || return 1
  [ -s "$CFG" ] && return 0
  mkdir -p "${CFG%/*}" 2>/dev/null
  cp -f "$CFGBAK" "$CFG" 2>/dev/null && { chmod 0600 "$CFG" 2>/dev/null; return 0; }
  return 1
}

# Set the flag without touching the rest of config.toml (seeds/keybox/targets are the user's). Back up first.
set_mask() {
  [ -f "$CFG" ] || { echo "SB_MASK=nocfg"; return 1; }
  cp -f "$CFG" "$CFG.sbhbak" 2>/dev/null
  if grep -qE '^[[:space:]]*mask_strongbox_feature' "$CFG"; then
    sed -i "s/^[[:space:]]*mask_strongbox_feature.*/mask_strongbox_feature = $1/" "$CFG"
  elif grep -q '^\[main\]' "$CFG"; then
    sed -i "/^\[main\]/a mask_strongbox_feature = $1" "$CFG"
  else
    printf '\n[main]\nmask_strongbox_feature = %s\n' "$1" >> "$CFG"
  fi
  echo "SB_MASK=$1"
}

# Apply the mask live (OMK caches the flag at daemon start) and give Play a fresh answer - no reboot for check 4.
restart_omk_play() {
  mkdir -p /data/adb/omk 2>/dev/null; touch /data/adb/omk/restart.all 2>/dev/null
  am force-stop com.android.vending >/dev/null 2>&1
  killall com.google.android.gms.unstable >/dev/null 2>&1 || pkill -f com.google.android.gms.unstable >/dev/null 2>&1
}

install_overlay() {
  [ -f "$OVZIP" ] || { echo "SB_OVERLAY=nozip"; return 1; }
  m=$(manager); [ -n "$m" ] || { echo "SB_OVERLAY=nomanager"; return 1; }
  mkdir -p "$HOME_DIR" 2>/dev/null
  $m "$OVZIP" > "$HOME_DIR/strongbox_install.log" 2>&1
  if [ $? -eq 0 ]; then rm -f "$OVDIR/disable" 2>/dev/null; echo "SB_OVERLAY=installed"; else echo "SB_OVERLAY=failed"; return 1; fi
}

remove_overlay() {
  [ -d "$OVDIR" ] || { echo "SB_OVERLAY=absent"; return 0; }
  if : > "$OVDIR/remove" 2>/dev/null; then echo "SB_OVERLAY=removing"; else echo "SB_OVERLAY=removefail"; return 1; fi
}

# An OhMyKeymint update that waits for the next boot while the hide is on: is it the patched build? The stock build
# ignores the mask, so after that boot check 4 would show StrongBox again while checks 1-3 stay hidden. The module
# manager's own Update button on the OhMyKeymint card installs exactly that (stock OMK), and so does a stock zip
# flashed by hand; this is how the WebUI and the Health check can say so BEFORE the reboot.
#   none     nothing is staged
#   sbh      it carries the omk-sbh build marker
#   stock    no marker and a newer version than the installed one: what an ordinary OMK update looks like
#   unknown  no marker, same or older version (a swap or reinstall): cannot tell, so nothing is claimed
staged_state() {
  [ -f "$OMKPEND/module.prop" ] || { echo none; return; }
  [ -f "$OMKPEND/omk-sbh" ] && { echo sbh; return; }
  _new=$(sed -n 's/^versionCode=//p' "$OMKPEND/module.prop" 2>/dev/null | head -n 1 | tr -cd '0-9')
  _cur=$(sed -n 's/^versionCode=//p' "$OMKMOD/module.prop" 2>/dev/null | head -n 1 | tr -cd '0-9')
  if [ -n "$_new" ] && [ -n "$_cur" ] && [ "$_new" -gt "$_cur" ]; then echo stock; else echo unknown; fi
}

# check 2 (VINTF) via SUSFS. Hide the StrongBox vintf fragments so libvintf stops declaring StrongBox;
# a detector that re-reads the manifest at runtime then sees none. GLOBAL across apps while applied, and a
# runtime apply clears on reboot - the flag + post-fs-data re-apply it each boot. Pairs with the scoped
# per-app module for the other checks. Uses the device's own SUSFS; this mounts nothing.
vintf_frags() {
  for d in /vendor/etc/vintf/manifest /odm/etc/vintf/manifest /vendor/etc/vintf /odm/etc/vintf; do
    for f in "$d"/*strongbox*.xml; do [ -f "$f" ] && echo "$f"; done
  done
}
vintf_apply() {
  command -v ksu_susfs >/dev/null 2>&1 || [ -x "$SUS" ] || { echo 0; return; }
  n=0
  for f in $(vintf_frags); do "$SUS" add_sus_path "$f" >/dev/null 2>&1 && n=$((n + 1)); done
  echo "$n"
}

quick() {
  _m=$(mask_state)
  if overlay_present; then echo "OVERLAY=yes"; else echo "OVERLAY=no"; fi
  echo "MASK=$_m"
  if overlay_present && [ "$_m" = on ]; then echo "HIDE=on"; else echo "HIDE=off"; fi
  # only matters (and is only looked at) while the mask is on
  if [ "$_m" = on ]; then echo "STAGED=$(staged_state)"; else echo "STAGED=none"; fi
}

case "$1" in
  quick) quick ;;
  status)
    quick
    # check 1: PackageManager feature (served by system_server; the overlay'd permissions file feeds it)
    pm list features 2>/dev/null | grep -qi "feature:$FEAT" && echo "PM=yes" || echo "PM=no"
    # check 2: any StrongBox VINTF fragment still readable
    v=no
    for f in /vendor/etc/vintf/manifest/*.xml /odm/etc/vintf/manifest/*.xml /vendor/etc/vintf/*.xml; do
      [ -f "$f" ] && grep -qi strongbox "$f" 2>/dev/null && v=yes
    done
    echo "VINTF=$v"
    # check 3: ServiceManager registration
    sc=$(service check "$SB_SVC" 2>/dev/null)
    case "$sc" in *": found"*) echo "SVC=yes" ;; *": not found"*) echo "SVC=no" ;; *) echo "SVC=unknown" ;; esac
    # check 4: ask keystore2 itself (ks2_state). Only if that method cannot run here do we fall back to what the
    # row used to mean - the mask flag's expectation - and KS2SRC says which one you are looking at.
    m=$(mask_state); k=$(ks2_state); ks=probe
    if [ "$k" = unknown ]; then k=$([ "$m" = on ] && echo hidden || echo unknown); ks=flag; fi
    echo "KS2=$k"
    echo "KS2SRC=$ks"
    [ -s "$CFGBAK" ] && echo "CFGBAK=yes" || echo "CFGBAK=no"
    echo "KILLHAL=$(sb_get killhal)"
    echo "OMKREDETECT=$(sb_get omkredetect)"
    echo "VARIANT=$(sb_variant "$m" "$k" "$ks")"
    echo "VINTFHIDE=$([ "$(sb_get vintf)" = 1 ] && echo on || echo off)"
    [ -f "$SBACK" ] && echo "ACK=yes" || echo "ACK=no"
    ;;
  ack)
    mkdir -p "$HOME_DIR" 2>/dev/null; date > "$SBACK" 2>/dev/null
    [ -f "$SBACK" ] && echo "SB_ACK=ok" || echo "SB_ACK=failed"
    ;;
  report)
    [ -f "$PROBE" ] || { echo "SB_REPORT=noprobe"; exit 1; }
    out=$(sh "$PROBE" 2>&1)
    printf '%s\n' "$out"
    p=$(printf '%s\n' "$out" | sed -n 's/^Saved: //p' | tail -n1)
    [ -n "$p" ] && echo "SB_REPORT=$p" || echo "SB_REPORT=done"
    ;;
  vintf)
    case "$2" in
      on)       sb_set vintf 1; echo "SB_VINTF_HIDDEN=$(vintf_apply)"; restart_omk_play; echo "SB_VINTF=on" ;;
      off)      sb_set vintf 0; echo "SB_VINTF=off"; echo "SB_VINTF_NOTE=reboot clears this boot's hide" ;;
      apply)    [ "$(sb_get vintf)" = 1 ] && echo "SB_VINTF_HIDDEN=$(vintf_apply)" || echo "SB_VINTF=off" ;;
      status|*) echo "SB_VINTF=$([ "$(sb_get vintf)" = 1 ] && echo on || echo off)"; echo "SB_VINTF_FRAGS=$(vintf_frags | wc -l)" ;;
    esac
    ;;
  mask)
    case "$2" in
      on)  set_mask true;  restart_omk_play ;;
      off) set_mask false; restart_omk_play ;;
      *)   echo "usage: strongbox.sh mask on|off"; exit 2 ;;
    esac
    ;;
  overlay-install) install_overlay ;;
  overlay-remove)  remove_overlay ;;
  backup-config)   backup_config && echo "SB_BACKUP=ok" ;;
  restore-config)  restore_config && echo "SB_RESTORE=ok" || echo "SB_RESTORE=skip" ;;
  cfg)             # cfg KEY [VAL]: read (no VAL) or write an overlay knob (killhal|omkredetect)
    if [ -n "$3" ]; then sb_set "$2" "$3" && echo "SB_CFG=$2=$(sb_get "$2")"; else echo "$(sb_get "$2")"; fi ;;
  enable)
    # Everything flips together at the next boot: the overlay (checks 1-3) is only mounted then, so the mask (check 4)
    # is written now but OMK is NOT restarted - applying it live would leave the phone half hidden until the reboot,
    # the very mismatch detectors flag. Overlay first: if it cannot be installed nothing else is changed, so a failed
    # enable never leaves the mask on by itself.
    [ -f "$CFG" ] || { echo "SB_ENABLE=nocfg"; exit 1; }
    backup_config
    install_overlay || { echo "SB_ENABLE=overlayfail"; exit 1; }
    set_mask true >/dev/null || { remove_overlay >/dev/null; echo "SB_ENABLE=maskfail"; exit 1; }
    echo "SB_ENABLE=ok"; echo "SB_REBOOT=needed"
    ;;
  disable)
    # same rule the other way: mask off in the file, overlay marked for removal, both take effect at the next boot
    backup_config
    [ "$(mask_state)" = on ] && set_mask false >/dev/null
    remove_overlay
    echo "SB_DISABLE=ok"; echo "SB_REBOOT=needed"
    ;;
  *)
    echo "usage: strongbox.sh status|report|mask on|off|cfg KEY [VAL]|overlay-install|overlay-remove|backup-config|restore-config|enable|disable"
    exit 2 ;;
esac
exit 0
