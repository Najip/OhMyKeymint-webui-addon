#!/system/bin/sh
# Which Play Integrity provider runs, when PIF Inject (KOWX712) and Play Integrity Fork (osm0sis) are both installed.
# Usage: sh pif_pick.sh use <id> <every installed provider id> | sync [kick] | release | pause|resume|ispaused <id>
#
# Hot switching: both stay switched on in the module manager, so both are loaded by Zygisk at boot, and the one not
# picked is paused in the way each one checks every time Play services' DroidGuard process starts:
#   PIF Inject:          /data/adb/pif_script_only (its own "script only" switch: no injection)
#   Play Integrity Fork: its classes.dex is set aside as classes.dex.omkpause (without it, it does nothing)
# Then DroidGuard and the Play Store are restarted, so the change is live at once. Only a provider that was not loaded
# at boot (it was switched off, or installed since) needs one reboot; pif_check.sh says when.
# Any other provider (unknown variant) is switched the old way (the manager's disable marker, a reboot).
# The pick is kept in /data/adb/omk_control/pif_pick; "sync" (at boot and after an update of a provider) applies it
# again, "release" (uninstall) goes back to the plain way: the picked one on, the other switched off by the manager.
ADB="${OMK_TEST_ADB:-/data/adb}"
MODS="$ADB/modules"; UPD="$ADB/modules_update"; HOME_DIR="$ADB/omk_control"
PICK="$HOME_DIR/pif_pick"; SO="$ADB/pif_script_only"; SO_OURS="$HOME_DIR/pif_so_ours"
PAUSED=classes.dex.omkpause

safe_id() { case "$1" in ''|*[!A-Za-z0-9._-]*) return 1 ;; esac; [ -d "$MODS/$1" ] || [ -d "$UPD/$1" ]; }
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
pause() {
  case "$(kind "$1")" in
    inject) [ -f "$SO" ] || { mkdir -p "$HOME_DIR" && : > "$SO" && : > "$SO_OURS"; } ;;
    fork) for _d in "$MODS/$1" "$UPD/$1"; do [ -f "$_d/classes.dex" ] && mv -f "$_d/classes.dex" "$_d/$PAUSED"; done ;;
  esac
  return 0
}
resume() {
  case "$(kind "$1")" in
    inject) [ -f "$SO_OURS" ] && rm -f "$SO" "$SO_OURS" ;;   # a script-only mode the user set in PIF's WebUI stays
    fork) for _d in "$MODS/$1" "$UPD/$1"; do
            if [ -f "$_d/$PAUSED" ]; then if [ -f "$_d/classes.dex" ]; then rm -f "$_d/$PAUSED"; else mv -f "$_d/$PAUSED" "$_d/classes.dex"; fi; fi
          done ;;
  esac
  return 0
}
kick() { for _p in com.google.android.gms.unstable com.android.vending; do killall "$_p" >/dev/null 2>&1 || pkill -f "$_p" >/dev/null 2>&1; done; }
# every installed provider (live or staged), as pif_check.sh finds them
all_ids() { sh "${0%/*}/pif_check.sh" 2>/dev/null | sed -n 's/^PIF_MOD=\([^|]*\)|.*/\1/p'; }

case "$1" in
  use)
    keep="$2"; shift 2
    safe_id "$keep" || { echo "PICK_RESULT=bad"; exit 0; }
    hot=1
    for i in "$@"; do safe_id "$i" || continue; case "$(kind "$i")" in inject|fork) ;; *) hot=0 ;; esac; done
    for i in "$@"; do
      safe_id "$i" || continue
      if [ "$hot" = 1 ]; then
        # all switched on (loaded at the next boot at the latest), the others paused
        for _d in "$MODS/$i" "$UPD/$i"; do [ -d "$_d" ] && rm -f "$_d/disable" "$_d/remove"; done
        if [ "$i" = "$keep" ]; then resume "$i"; else pause "$i"; fi
      else
        resume "$i"
        for _d in "$MODS/$i" "$UPD/$i"; do
          [ -d "$_d" ] || continue
          if [ "$i" = "$keep" ]; then rm -f "$_d/disable" "$_d/remove"; else : > "$_d/disable"; fi
        done
      fi
    done
    mkdir -p "$HOME_DIR"
    if [ "$hot" = 1 ]; then echo "$keep" > "$PICK"; kick; else rm -f "$PICK"; fi
    echo "PICK_HOT=$hot"; echo "PICK_RESULT=ok" ;;
  sync)
    [ -f "$PICK" ] || exit 0
    keep=$(head -n 1 "$PICK")
    ids=$(all_ids)
    if ! printf '%s\n' "$ids" | grep -qx "$keep"; then
      # the picked one is gone: nothing stays paused
      for i in $ids; do resume "$i"; done; rm -f "$PICK"
    else
      for i in $ids; do if [ "$i" = "$keep" ]; then resume "$i"; else pause "$i"; fi; done
    fi
    [ "$2" = kick ] && kick
    exit 0 ;;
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
    safe_id "$2" || { echo 0; exit 0; }
    case "$(kind "$2")" in
      inject) [ -f "$SO" ] && [ -f "$SO_OURS" ] && { echo 1; exit 0; } ;;
      fork) [ -f "$MODS/$2/$PAUSED" ] && [ ! -f "$MODS/$2/classes.dex" ] && { echo 1; exit 0; } ;;
    esac
    echo 0; exit 0 ;;
  pause) safe_id "$2" && pause "$2"; exit 0 ;;
  resume) safe_id "$2" && resume "$2"; exit 0 ;;
esac
exit 0
