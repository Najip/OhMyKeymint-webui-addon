#!/system/bin/sh
# Which Play Integrity provider runs, when PIF Inject (KOWX712) and Play Integrity Fork (osm0sis) are both installed.
# Usage: sh pif_pick.sh use <id> <every installed provider id> | sync [kick|boot] | keep <id> | release |
#                       pause|resume|ispaused <id>
#
# Hot switching: both stay switched on in the module manager, so both are loaded by Zygisk at boot, and the one not
# picked is paused in the way each one checks every time Play services' DroidGuard process starts:
#   PIF Inject:          /data/adb/pif_script_only (its own "script only" switch: no injection)
#   Play Integrity Fork: its classes.dex is set aside as classes.dex.omkpause (without it, it does nothing)
# Then DroidGuard and the Play Store are restarted, so the change is live at once.
#
# A provider that was not loaded at this boot (switched off at boot, or installed since) cannot take over before a
# reboot. Picking it changes nothing now: the one that runs keeps running, the picked one stays paused, and "sync boot"
# makes the switch when the phone starts again. So there is never a time without a provider at work.
#
# Keeping both needs one more thing. Play Integrity Fork (builds with the id playintegrityfork) marks the module id
# playintegrityfix for removal every time it starts (its common_setup.sh, run by its installer and by its
# post-fs-data.sh), and that id is PIF Inject's too. KernelSU and APatch delete marked modules at the start of a boot,
# before the boot scripts run, so that marker waits for the next boot: "sync boot" (service.sh, after post-fs-data)
# takes it off again while a pick says both are kept. At that point of a boot a marker on a module that is still there
# can only come from a boot script: one the user set in the manager was carried out before the scripts ran.
# Magisk looks at the markers once more right after the post-fs-data scripts, so there PIF Inject is gone in the same
# boot: the two cannot be kept together, and the plain way below is used.
#
# The plain way (any other pair of providers, or a manager where the two cannot be kept): the manager's disable
# marker, and a reboot.
# The pick is kept in /data/adb/omk_control/pif_pick; "sync" (after an update of a provider) applies it again,
# "release" (uninstall) goes back to the plain way: the picked one on, the other switched off by the manager.
ADB="${OMK_TEST_ADB:-/data/adb}"
MODS="$ADB/modules"; UPD="$ADB/modules_update"; HOME_DIR="$ADB/omk_control"
PICK="$HOME_DIR/pif_pick"; SO="$ADB/pif_script_only"; SO_OURS="$HOME_DIR/pif_so_ours"
PAUSED=classes.dex.omkpause
SNAP="$HOME_DIR/boot_modules.txt"

D="${0%/*}"; [ "$D" = "$0" ] && D=.
safe_id() { case "$1" in ''|.|..|-*|*[!A-Za-z0-9._-]*) return 1 ;; esac; [ -d "$MODS/$1" ] || [ -d "$UPD/$1" ]; }
prop_of() { if [ -f "$UPD/$1/module.prop" ]; then echo "$UPD/$1/module.prop"; else echo "$MODS/$1/module.prop"; fi; }
# inject | fork | other, from name / author (the same rules as pif_check.sh)
kind() {
  _p=$(sed -n -e 's/^name=//p' -e 's/^author=//p' -e 's/^updateJson=//p' "$(prop_of "$1")" 2>/dev/null | tr '\n' ' ')
  case "$_p" in
    *[Ii][Nn][Jj][Ee][Cc][Tt]*) echo inject ;;
    *[Oo][Ss][Mm]0[Ss][Ii][Ss]*|*[Ff][Oo][Rr][Kk]*) echo fork ;;
    *) echo other ;;
  esac
}
# Can PIF Inject and Play Integrity Fork stay installed together? Only where marked modules are deleted at the start of
# a boot and not again after the boot scripts: KernelSU and APatch (the same test as pif_check.sh's mgr).
keep2() {
  case "$OMK_TEST_MGR" in ksu|apatch) return 0 ;; ?*) return 1 ;; esac
  for _k in "$ADB/ksud" "$ADB/ksu/bin/ksud" "$ADB/apd" "$ADB/ap/bin/apd"; do [ -x "$_k" ] && return 0; done
  return 1
}
# Was this provider loaded at this boot (its Zygisk part is in memory)? From pif_check.sh's boot snapshot. Without a
# snapshot of this boot that is not known: then one that is switched on and has its zygisk folder in the live folder
# counts as loaded (a fresh install has it only in modules_update until the next boot). The same rule as in pif_check.sh.
loaded() {
  _b=$(cat "${OMK_TEST_BOOTID_FILE:-/proc/sys/kernel/random/boot_id}" 2>/dev/null)
  if [ -n "$_b" ] && [ -f "$SNAP" ] && [ "$(sed -n 's/^#boot=//p' "$SNAP" | head -n 1)" = "$_b" ]; then
    while IFS='|' read -r _si _sn _se; do
      [ "$_si" = "$1" ] && [ "$_se" = 1 ] && return 0
    done < "$SNAP"
    return 1
  fi
  [ -d "$MODS/$1/zygisk" ] && [ ! -f "$MODS/$1/disable" ] && [ ! -f "$MODS/$1/remove" ]
}
# pause / resume set CH=1 when they changed something (then Play services are worth restarting)
CH=0
pause() {
  case "$(kind "$1")" in
    inject) [ -f "$SO" ] || { mkdir -p "$HOME_DIR" && : > "$SO" && : > "$SO_OURS" && CH=1; } ;;
    fork) for _d in "$MODS/$1" "$UPD/$1"; do [ -f "$_d/classes.dex" ] && mv -f "$_d/classes.dex" "$_d/$PAUSED" && CH=1; done ;;
  esac
  return 0
}
resume() {
  case "$(kind "$1")" in
    inject) [ -f "$SO_OURS" ] && { [ -f "$SO" ] && CH=1; rm -f "$SO" "$SO_OURS"; } ;;   # a script-only mode the user set in PIF's WebUI stays
    fork) for _d in "$MODS/$1" "$UPD/$1"; do
            if [ -f "$_d/$PAUSED" ]; then if [ -f "$_d/classes.dex" ]; then rm -f "$_d/$PAUSED"; else mv -f "$_d/$PAUSED" "$_d/classes.dex" && CH=1; fi; fi
          done ;;
  esac
  return 0
}
kick() { for _p in com.google.android.gms.unstable com.android.vending; do killall "$_p" >/dev/null 2>&1 || pkill -f "$_p" >/dev/null 2>&1; done; }
# every installed provider (live or staged), as pif_check.sh finds them
all_ids() { sh "$D/pif_check.sh" 2>/dev/null | sed -n 's/^PIF_MOD=\([^|]*\)|.*/\1/p'; }
# 1 when that provider is paused now (a copy that is only staged counts by its staged files, as in pif_check.sh)
is_paused() {
  case "$(kind "$1")" in
    inject) [ -f "$SO" ] && [ -f "$SO_OURS" ] && return 0 ;;
    fork) _pd="$MODS/$1"; [ -f "$_pd/classes.dex" ] || [ -f "$_pd/$PAUSED" ] || _pd="$UPD/$1"
          [ -f "$_pd/$PAUSED" ] && [ ! -f "$_pd/classes.dex" ] && return 0 ;;
  esac
  return 1
}

case "$1" in
  use)
    [ $# -ge 2 ] || { echo "PICK_RESULT=bad"; exit 0; }
    keep="$2"; shift 2
    safe_id "$keep" || { echo "PICK_RESULT=bad"; exit 0; }
    # hot: a pair of PIF Inject and Play Integrity Fork on a manager that keeps both. One provider alone has nothing to
    # be switched with: the plain way.
    hot=1; keep2 || hot=0; cnt=0
    for i in "$@"; do safe_id "$i" || continue; cnt=$((cnt + 1)); case "$(kind "$i")" in inject|fork) ;; *) hot=0 ;; esac; done
    [ "$cnt" -gt 1 ] || hot=0
    mkdir -p "$HOME_DIR"
    live=1
    if [ "$hot" = 1 ]; then
      # All switched on, so all are loaded at the next boot at the latest. A removal that was asked for is only taken
      # back for the one picked: for another provider it stays as it is ("keep" takes it back).
      for i in "$@"; do
        safe_id "$i" || continue
        for _d in "$MODS/$i" "$UPD/$i"; do
          [ -d "$_d" ] || continue
          rm -f "$_d/disable"; [ "$i" = "$keep" ] && rm -f "$_d/remove"
        done
      done
      echo "$keep" > "$PICK"
      if loaded "$keep"; then
        for i in "$@"; do safe_id "$i" || continue; if [ "$i" = "$keep" ]; then resume "$i"; else pause "$i"; fi; done
        [ "$CH" = 1 ] && kick
      else
        # not loaded yet: it takes over at the next boot (sync boot). Until then it stays paused and nothing else changes.
        live=0; pause "$keep"
      fi
    else
      for i in "$@"; do
        safe_id "$i" || continue
        resume "$i"
        for _d in "$MODS/$i" "$UPD/$i"; do
          [ -d "$_d" ] || continue
          if [ "$i" = "$keep" ]; then rm -f "$_d/disable" "$_d/remove"; else : > "$_d/disable"; fi
        done
      done
      rm -f "$PICK"
    fi
    echo "PICK_HOT=$hot"; echo "PICK_LIVE=$live"; echo "PICK_RESULT=ok" ;;
  sync)
    if [ ! -f "$PICK" ]; then
      # No pick, so nothing of ours may stay paused. A leftover (a provider removed in the manager while it was paused
      # and installed again later, a lost pick file) would keep a provider silent with nothing left to switch it by.
      if [ -f "$SO_OURS" ]; then [ -f "$SO" ] && CH=1; rm -f "$SO" "$SO_OURS"; fi
      for _f in "$MODS"/*/"$PAUSED" "$UPD"/*/"$PAUSED"; do
        [ -f "$_f" ] || continue
        if [ -f "${_f%/*}/classes.dex" ]; then rm -f "$_f"; else mv -f "$_f" "${_f%/*}/classes.dex" && CH=1; fi
      done
      [ "$CH" = 1 ] && [ -n "$2" ] && kick
      exit 0
    fi
    keep=$(head -n 1 "$PICK")
    ids=$(all_ids)
    if ! printf '%s\n' "$ids" | grep -qxF -- "$keep"; then
      # the picked one is gone: nothing stays paused
      for i in $ids; do resume "$i"; done; rm -f "$PICK"
      [ "$2" = kick ] && kick
      exit 0
    fi
    if [ "$2" = boot ]; then
      # The marker Play Integrity Fork's boot script has just put on the other provider (see the top of this file).
      if [ "$(printf '%s\n' "$ids" | grep -c .)" -gt 1 ] && keep2; then for i in $ids; do rm -f "$MODS/$i/remove"; done; fi
      # everything switched on is loaded now: the pick takes over, the others are paused
      for i in $ids; do if [ "$i" = "$keep" ]; then resume "$i"; else pause "$i"; fi; done
      [ "$CH" = 1 ] && kick
      exit 0
    fi
    if loaded "$keep"; then
      for i in $ids; do if [ "$i" = "$keep" ]; then resume "$i"; else pause "$i"; fi; done
    else
      pause "$keep"   # waiting for the next boot: an update may have brought its files back
    fi
    [ "$2" = kick ] && kick
    exit 0 ;;
  keep)   # do not remove this provider at the next boot after all
    safe_id "$2" || { echo "PICK_RESULT=bad"; exit 0; }
    rm -f "$MODS/$2/remove" "$UPD/$2/remove"
    echo "PICK_RESULT=ok" ;;
  release)
    # this module goes away: back to the plain way. The picked one keeps running; any other is switched off with the
    # manager's marker (from the next boot) and gets its files back, so nothing stays half paused.
    keep=$(head -n 1 "$PICK" 2>/dev/null)
    for i in $(all_ids); do
      if [ -n "$keep" ] && [ "$i" != "$keep" ]; then
        for _d in "$MODS/$i" "$UPD/$i"; do [ -d "$_d" ] && : > "$_d/disable"; done
      fi
      resume "$i"
    done
    rm -f "$PICK"; exit 0 ;;
  ispaused)   # 1 when that provider is paused now
    safe_id "$2" && is_paused "$2" && { echo 1; exit 0; }
    echo 0; exit 0 ;;
  pause) safe_id "$2" && pause "$2"; exit 0 ;;
  resume) safe_id "$2" && resume "$2"; exit 0 ;;
esac
exit 0
