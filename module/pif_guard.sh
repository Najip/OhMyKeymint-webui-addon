#!/system/bin/sh
# Keeps the Play Integrity providers as they were when one of them is updated outside this addon: with the Update
# button on its card in the root manager (KernelSU, APatch, Magisk and their forks), or its zip installed there.
#
# The manager's installer then does three things that this addon's own provider install (selfupdate.sh pif-install)
# takes back at once, and that break the setup the Play Integrity tab keeps:
#   1. Play Integrity Fork's installer marks the module id playintegrityfix for removal (its common_setup.sh), and that
#      is PIF Inject's id. The manager deletes marked modules at the start of the next boot, before any module's own
#      boot script runs, so pif_pick.sh (service.sh) comes too late: PIF Inject was gone after the reboot.
#   2. The installer takes the disable marker off the module it installs (installer.sh of KernelSU, APatch, Magisk):
#      a provider that was switched off is on after the reboot, next to the one that runs.
#   3. The staged copy of a paused Play Integrity Fork has its classes.dex again: after the reboot it works next to the
#      picked provider until service.sh pauses it.
# What is done instead, for an update only (a provider whose files were in place before; a first install from the
# manager is left the way its installer wants it, it may be meant to replace the other provider):
#   1. a removal marker that appeared on another provider together with that update is taken back. Not on a copy of
#      the same provider under its former id (Play Integrity Fork moving from playintegrityfix to playintegrityfork:
#      that copy is meant to go), and not a removal that was asked for before the update.
#   2. a provider that was switched off before the update is switched off again. The managers carry a disable marker
#      of the live folder over to the updated copy when they apply it.
#   3. with a hot-swap pick (pif_pick.sh), the staged copy is paused like the live one.
#
# The state compared with is /data/adb/omk_control/pif_guard.base, one line per installed provider:
#   id|placed|disable|remove|staged|update
#   placed   1 when its files are in the live folder (so a staged copy is an update), 0 for a first install not
#            booted yet; disable, remove: the manager's markers in the live folder (1/0); staged: inode:mtime of
#            modules_update/<id> (the managers make that folder new for every install), or -; update: mtime of the
#            live folder's update marker, or -
# It is written at boot (service.sh, after the pick is applied), after this addon's own provider steps (selfupdate.sh),
# and after every look. An update from the manager is a staged copy whose update marker was touched since the record.
# The installer touches that marker last (after the provider's customize.sh, right before it takes off the disable and
# remove markers of the module it installs), so a new staged copy without it is still being installed: a look then
# changes and records nothing (busy), and the next one compares the finished install with the state from before it.
# That is what tells the markers the installer changed from the user's own. It is acted on at two points:
#   look   the new-app monitor (autotarget.sh), within one look (20 s) of a change of these markers
#   boot   a common post-fs-data script, /data/adb/post-fs-data.d/omk_control_pif_guard.sh ("install" puts it there,
#          uninstall.sh takes it away). The managers run those scripts before they apply staged updates and delete
#          marked modules, so a reboot right after the update is in time too.
# Nothing happens while this addon is switched off or marked for removal in the manager.
#
# Usage: sh pif_guard.sh base | look | boot | install | uninstall | sig
# The new-app monitor sources this file with PIF_GUARD_LIB=1 for pg_sig alone, so that a look starts no process.

PG_ADB="${OMK_TEST_ADB:-/data/adb}"
PG_BASE="$PG_ADB/omk_control/pif_guard.base"
# pg_sig: the markers of the recorded providers and every staged install, into $PG_SIG (shell built-ins only)
pg_sig() {
  PG_SIG=""
  if [ -f "$PG_BASE" ]; then
    while IFS='|' read -r _gi _gr; do
      case "$_gi" in ''|'#'*) continue ;; esac
      PG_SIG="$PG_SIG $_gi:"
      [ -e "$PG_ADB/modules/$_gi/update" ] && PG_SIG="${PG_SIG}u"
      [ -e "$PG_ADB/modules/$_gi/remove" ] && PG_SIG="${PG_SIG}r"
      [ -e "$PG_ADB/modules/$_gi/disable" ] && PG_SIG="${PG_SIG}d"
      [ -d "$PG_ADB/modules_update/$_gi" ] && PG_SIG="${PG_SIG}s"
    done < "$PG_BASE"
  fi
  for _gd in "$PG_ADB/modules_update"/*/; do [ -d "$_gd" ] && PG_SIG="$PG_SIG +$_gd"; done
  return 0
}
[ "${PIF_GUARD_LIB:-}" = 1 ] && return 0

ADB=$PG_ADB
MODS="$ADB/modules"; UPD="$ADB/modules_update"; HOME_DIR="$ADB/omk_control"
BASE=$PG_BASE; LOG="$HOME_DIR/pif_guard.log"; HOLD="$HOME_DIR/pif_guard.hold"; PICK="$HOME_DIR/pif_pick"
HOOK_DIR="$ADB/post-fs-data.d"; HOOK="$HOOK_DIR/omk_control_pif_guard.sh"
case "$0" in */*) MODDIR="${0%/*}" ;; *) MODDIR=. ;; esac
_CR=$(printf '\r')

# one key of a module.prop into $PV (no process)
propv() { PV=""; { while IFS= read -r _l || [ -n "$_l" ]; do case "$_l" in "$1="*) _l=${_l#*=}; PV=${_l%"$_CR"}; return 0 ;; esac; done < "$2"; } 2>/dev/null; return 0; }
# a Play Integrity provider, by its id or name (the rule of pif_check.sh)
is_pif() {
  case "$1 $2" in
    *[Pp][Ll][Aa][Yy][Ii][Nn][Tt][Ee][Gg][Rr][Ii][Tt][Yy]*) return 0 ;;
    *[Pp][Ll][Aa][Yy]" "[Ii][Nn][Tt][Ee][Gg][Rr][Ii][Tt][Yy]*) return 0 ;;
    *[Pp][Ll][Aa][Yy]_[Ii][Nn][Tt][Ee][Gg][Rr][Ii][Tt][Yy]*) return 0 ;;
    *[Pp][Ll][Aa][Yy]-[Ii][Nn][Tt][Ee][Gg][Rr][Ii][Tt][Yy]*) return 0 ;;
  esac
  return 1
}
# inject | fork | other into $K, from name, author and update link (the rule of pif_pick.sh); the staged copy first
kind() {
  _kf="$UPD/$1/module.prop"; [ -f "$_kf" ] || _kf="$MODS/$1/module.prop"
  propv name "$_kf"; _k=$PV; propv author "$_kf"; _k="$_k $PV"; propv updateJson "$_kf"; _k="$_k $PV"
  case "$_k" in
    *[Ii][Nn][Jj][Ee][Cc][Tt]*) K=inject ;;
    *[Oo][Ss][Mm]0[Ss][Ii][Ss]*|*[Ff][Oo][Rr][Kk]*) K=fork ;;
    *) K=other ;;
  esac
}
# its files are in the live folder, not only what a first install leaves there until the boot (pif_check.sh's rule)
in_place() { for _f in "$MODS/$1"/*; do case "${_f##*/}" in module.prop|update|disable|remove|'*') ;; *) return 0 ;; esac; done; return 1; }
# the staged copy of that id into $ST: inode:mtime of its folder, or -; its live update marker into $UT: mtime, or -
stg() { ST=$(stat -c '%i:%Y' "$UPD/$1" 2>/dev/null); [ -n "$ST" ] || ST=-; }
upd() { UT=$(stat -c '%Y' "$MODS/$1/update" 2>/dev/null); [ -n "$UT" ] || UT=-; }
# seconds an install must be finished before it is acted on (the installer's last two commands come right after its
# update marker); tests set 0
SETTLE="${OMK_TEST_SETTLE:-2}"
# every installed provider, live or staged, into $IDS
pif_ids() {
  IDS=" "
  for _d in "$MODS"/*/ "$UPD"/*/; do
    [ -f "$_d/module.prop" ] || continue
    _i=${_d%/}; _i=${_i##*/}
    case "$_i" in *[!A-Za-z0-9._-]*) continue ;; esac
    case "$IDS" in *" $_i "*) continue ;; esac
    propv name "$_d/module.prop"
    is_pif "$_i" "$PV" && IDS="$IDS$_i "
  done
}
# This addon installs or reverts a provider itself right now (selfupdate.sh writes its pid here while it runs the
# manager's installer): its own steps take care of the markers, and it records the state when it is done.
held() {
  [ -f "$HOLD" ] || return 1
  _hp=""; read -r _hp < "$HOLD"
  case "$_hp" in ''|*[!0-9]*) return 1 ;; esac
  [ -r "/proc/$_hp/cmdline" ] && tr '\0' ' ' < "/proc/$_hp/cmdline" 2>/dev/null | grep -q selfupdate
}
# one line in pif_guard.log (the newest are kept), and in the debug log while that is on
note() {
  _ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)
  mkdir -p "$HOME_DIR" 2>/dev/null
  printf '%s %s\n' "$_ts" "$1" >> "$LOG" 2>/dev/null
  [ -f "$HOME_DIR/debug_log" ] && printf '%s pif-guard: %s\n' "$_ts" "$1" >> "$HOME_DIR/debug.log" 2>/dev/null
  return 0
}

base() {
  pif_ids
  mkdir -p "$HOME_DIR" 2>/dev/null || return 0
  {
    echo "#pif_guard 1"
    for _i in $IDS; do
      _p=0; in_place "$_i" && _p=1
      _di=0; [ -f "$MODS/$_i/disable" ] && _di=1
      _re=0; [ -f "$MODS/$_i/remove" ] && _re=1
      stg "$_i"; upd "$_i"
      echo "$_i|$_p|$_di|$_re|$ST|$UT"
    done
  } > "$BASE.$$" && mv -f "$BASE.$$" "$BASE"
  rm -f "$BASE.$$"
  return 0
}

# $1: look (the system runs: the pick is applied the usual way) | boot (nothing is applied yet: staged copies and marked
# modules are as the manager left them)
repair() {
  [ -f "$BASE" ] || { echo "GUARD_RESULT=nobase"; return 0; }
  now=$(date +%s); ups=""; wasoff=""; busy=0
  while IFS='|' read -r i p d r s u; do
    case "$i" in ''|'#'*|*[!A-Za-z0-9._-]*) continue ;; esac
    [ "$p" = 1 ] && [ -d "$UPD/$i" ] || continue
    upd "$i"
    case "$UT" in -|*[!0-9]*) UT=0 ;; esac
    if [ "$UT" != 0 ] && [ "$UT" != "$u" ] && [ $((now - UT)) -ge "$SETTLE" ]; then
      # an install finished since the record: its update marker is new
      ups="$ups $i"; [ "$d" = 1 ] && wasoff="$wasoff $i"
    elif [ "$1" != boot ]; then
      # A staged copy that is not the one recorded, and no new update marker yet: still being installed. Only for a
      # while, though: one that something else changed counts as nothing new once it is two minutes old.
      stg "$i"
      if [ "$ST" != "$s" ]; then
        _sm=${ST#*:}; case "$_sm" in ''|*[!0-9]*) _sm=0 ;; esac
        [ $((now - _sm)) -lt 120 ] && busy=1
      fi
    fi
  done < "$BASE"
  [ "$busy" = 1 ] && { echo "GUARD_RESULT=busy"; return 0; }
  [ -n "$ups" ] || { echo "GUARD_RESULT=none"; return 0; }
  kept=""; off=""
  for x in $ups; do
    propv version "$UPD/$x/module.prop"
    note "$x was updated in the module manager (to ${PV:-?}, at the next reboot)"
    # 2. switched off before: off again
    case " $wasoff " in *" $x "*)
      if [ ! -f "$MODS/$x/disable" ]; then
        : > "$MODS/$x/disable"; : > "$UPD/$x/disable"
        off="$off $x"; note "$x: it was switched off before the update and its installer switched it on: off again"
      fi ;;
    esac
    # 1. a removal its installer put on another provider
    kind "$x"; kx=$K
    while IFS='|' read -r y p d r s u; do
      case "$y" in ''|'#'*|*[!A-Za-z0-9._-]*) continue ;; esac
      [ "$y" != "$x" ] && [ "$r" = 0 ] && [ -f "$MODS/$y/remove" ] || continue
      kind "$y"; [ "$K" = "$kx" ] && continue
      rm -f "$MODS/$y/remove"
      kept="$kept $y"; note "$y: the installer of $x marked it for removal: taken back, it stays installed"
    done < "$BASE"
  done
  # 3. paused like the live copy. At boot only the staged copies (nothing else is loaded yet; service.sh applies the
  # pick in full later), while running the usual sync.
  paused=0
  if [ -f "$PICK" ] && [ -f "$MODDIR/pif_pick.sh" ]; then
    if [ "$1" = boot ]; then
      pk=""; read -r pk < "$PICK"
      for x in $ups; do [ "$x" = "$pk" ] || { sh "$MODDIR/pif_pick.sh" pause "$x" >/dev/null 2>&1; paused=1; }; done
    else
      sh "$MODDIR/pif_pick.sh" sync >/dev/null 2>&1; paused=1
    fi
  fi
  [ -f "$LOG" ] && [ "$(wc -l < "$LOG")" -gt 100 ] && { tail -n 50 "$LOG" > "$LOG.tmp" && mv -f "$LOG.tmp" "$LOG"; }
  echo "GUARD_UPDATED=${ups# }"
  echo "GUARD_KEPT=${kept# }"
  echo "GUARD_OFF=${off# }"
  echo "GUARD_PICK=$paused"
  echo "GUARD_RESULT=fixed"
  return 0
}

# The common post-fs-data script. It finds this module from its own path (…/post-fs-data.d/.. is /data/adb), and it
# deletes itself once this addon is gone (its data folder too: the module folder can be missing that early on old
# managers that mount it later).
hook_text() {
  cat <<'EOF'
#!/system/bin/sh
# OhMyKeymint-webui-addon (omk_control): put here by its pif_guard.sh and removed with it. The root manager runs this
# before it applies module updates and deletes modules marked for removal, so a Play Integrity provider updated in the
# manager cannot take the other one with it, or switch on one that was off (see pif_guard.sh in that module).
case "$0" in */*) A="${0%/*}/.." ;; *) A=/data/adb ;; esac
M="$A/modules/omk_control"
if [ ! -d "$M" ] && [ ! -d "$A/omk_control" ]; then rm -f "$0"; exit 0; fi
if [ -f "$M/disable" ] || [ -f "$M/remove" ] || [ ! -f "$M/pif_guard.sh" ]; then exit 0; fi
sh "$M/pif_guard.sh" boot >/dev/null 2>&1
exit 0
EOF
}
install_hook() {
  _t=$(hook_text)
  [ -x "$HOOK" ] && [ "$(cat "$HOOK" 2>/dev/null)" = "$_t" ] && return 0
  mkdir -p "$HOOK_DIR" 2>/dev/null || return 0
  if printf '%s\n' "$_t" > "$HOOK.$$" && chmod 755 "$HOOK.$$" && mv -f "$HOOK.$$" "$HOOK"; then :; else rm -f "$HOOK.$$"; fi
  return 0
}

case "$1" in
  base) base ;;
  look)
    if held; then echo "GUARD_RESULT=held"; exit 0; fi
    # busy: the record stays as it was before that install, for the next look
    out=$(repair look); printf '%s\n' "$out"
    case "$out" in *GUARD_RESULT=busy*) ;; *) base ;; esac ;;
  boot) repair boot ;;
  install) install_hook ;;
  uninstall) rm -f "$HOOK" ;;
  sig) pg_sig; printf '%s\n' "$PG_SIG" ;;
  *) echo "usage: pif_guard.sh base | look | boot | install | uninstall | sig" >&2; exit 2 ;;
esac
exit 0
