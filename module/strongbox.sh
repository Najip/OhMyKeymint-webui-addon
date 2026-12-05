#!/system/bin/sh
# strongbox.sh - StrongBox hide engine for the OMK WebUI addon (lean; gating comes later).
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
# module overlay only at boot. The mask flip alone is applied live by restarting OMK, no reboot needed.
#
# Commands: status | report | mask on|off | overlay-install | overlay-remove | enable | disable
# Output is KEY=VAL lines the WebUI parses, except report (writes a .txt and prints its path).

MODDIR=${0%/*}
CFG=${OMK_TEST_CFG:-/data/misc/keystore/omk/config.toml}
MODS=${OMK_TEST_MODS:-/data/adb/modules}
HOME_DIR=${OMK_TEST_HOME:-/data/adb/omk_control}
CFGBAK="$HOME_DIR/omk-config.bak"   # full backup of OMK's config.toml, taken before an omk-sbh swap (seeds/keybox/targets)
SBCFG=${OMK_TEST_SBCFG:-/data/adb/sbhide/config}   # the headless overlay's own knobs: killhal (check 3), omkredetect
OVZIP="$MODDIR/strongbox/sbhide-overlay-v0.0.1.zip"
PROBE="$MODDIR/strongbox/probe.sh"
OVID=sbhide_test
OVDIR="$MODS/$OVID"
OMKMOD=${OMK_TEST_OMKMOD:-/data/adb/modules/oh_my_keymint}   # the OMK module tree, used only to tell stock OMK from omk-sbh
FEAT=android.hardware.strongbox_keystore
SB_SVC=android.hardware.security.keymint.IKeyMintDevice/strongbox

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
overlay_present() { [ -f "$OVDIR/module.prop" ] && [ ! -e "$OVDIR/remove" ]; }

# Which OMK is installed: the patched omk-sbh (honours the mask, so check 4 hides) or stock OMK (ignores the flag)?
# They are metadata-identical, so we confirm it two ways: a build marker the omk-sbh build stamps into the module, or
# the one log line only the patched build emits. Unconfirmable -> "unknown" (a soft note, never a failure).
sb_variant() {
  [ -f "$OMKMOD/omk-sbh" ] && { echo sbh; return; }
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
  if [ $? -eq 0 ]; then echo "SB_OVERLAY=installed"; else echo "SB_OVERLAY=failed"; return 1; fi
}

remove_overlay() {
  [ -d "$OVDIR" ] || { echo "SB_OVERLAY=absent"; return 0; }
  if : > "$OVDIR/remove" 2>/dev/null; then echo "SB_OVERLAY=removing"; else echo "SB_OVERLAY=removefail"; return 1; fi
}

case "$1" in
  status)
    echo "OVERLAY=$(overlay_present && echo yes || echo no)"
    echo "MASK=$(mask_state)"
    if overlay_present && [ "$(mask_state)" = on ]; then echo "HIDE=on"; else echo "HIDE=off"; fi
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
    # check 4: the shell can't read keystore2 reliably on most devices; it's the mask's job. Report the expectation.
    echo "KS2=$([ "$(mask_state)" = on ] && echo hidden || echo unknown)"
    [ -s "$CFGBAK" ] && echo "CFGBAK=yes" || echo "CFGBAK=no"
    echo "KILLHAL=$(sb_get killhal)"
    echo "OMKREDETECT=$(sb_get omkredetect)"
    echo "VARIANT=$(sb_variant)"
    ;;
  report)
    [ -f "$PROBE" ] || { echo "SB_REPORT=noprobe"; exit 1; }
    out=$(sh "$PROBE" 2>&1)
    printf '%s\n' "$out"
    p=$(printf '%s\n' "$out" | sed -n 's/^Saved: //p' | tail -n1)
    [ -n "$p" ] && echo "SB_REPORT=$p" || echo "SB_REPORT=done"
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
    # check 4 on now (live), checks 1-3 via the overlay at the next boot
    backup_config
    set_mask true
    install_overlay || { echo "SB_ENABLE=overlayfail"; exit 1; }
    restart_omk_play
    echo "SB_ENABLE=ok"; echo "SB_REBOOT=needed"
    ;;
  disable)
    backup_config
    set_mask false
    remove_overlay
    restart_omk_play
    echo "SB_DISABLE=ok"; echo "SB_REBOOT=needed"
    ;;
  *)
    echo "usage: strongbox.sh status|report|mask on|off|cfg KEY [VAL]|overlay-install|overlay-remove|backup-config|restore-config|enable|disable"
    exit 2 ;;
esac
exit 0
