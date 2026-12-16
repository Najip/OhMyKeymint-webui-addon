#!/system/bin/sh
# Adds newly installed apps to OMK's "scoop" list (injector.toml) while the switch in the
# Targets tab is on. It only looks at the package list when Android changes it, and it never
# adds an app that was already installed before (the first run just records what exists).
# The same loop keeps the Trust tab's patch dates on PIF's date while their choice is "PIF" (patch_sync.sh), so that
# needs no second process: one stat of a few files per look, and nothing at all while no date follows PIF.
# It also notices a Play Integrity provider updated in the root manager and has pif_guard.sh put back what that
# installer took away: a few file tests per look, and the script itself only runs when one of them changed.
#   sh autotarget.sh start|stop|restart|status|scan|run
MODDIR="${0%/*}"
PATH="$PATH:/data/adb/ksu/bin:/data/adb/ap/bin:/data/adb/magisk"
ADB="${OMK_TEST_ADB:-/data/adb}"
CFG="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
HOME_DIR="$ADB/omk_control"
INJ="$CFG/injector.toml"
FLAG="$HOME_DIR/auto_target"          # "0" = off; missing or anything else = on
KNOWN="$HOME_DIR/auto_known.list"     # third-party apps seen at the last look
SKIP="$HOME_DIR/auto_skip.list"       # apps the user switched off in the Targets tab (written by the WebUI): a reinstall keeps them off
LOG="$HOME_DIR/auto_target.log"       # "<epoch> <package>" per app added
PIDF="$HOME_DIR/autotarget.pid"
FOLLOW="$HOME_DIR/patch_follow"       # patch dates that follow PIF (patch_sync.sh)
PSYNC="$MODDIR/patch_sync.sh"
GUARD="$MODDIR/pif_guard.sh"          # Play Integrity providers updated in the root manager (pif_guard.sh)
PKGLIST="${OMK_TEST_PKGLIST:-/data/system/packages.list}"
EXCL="$MODDIR/exclude.list"
INTERVAL="${OMK_TEST_INTERVAL:-20}"
PKG_ERE='^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$'

# awk program: reads the top-level `scoop = [...]` array of injector.toml.
#   mode=list : print the entries
#   mode=add  : print the file with the entries from addf appended (multi-line form);
#               if there is no scoop key, one is created before the first table.
# Everything else, including [scoop.*] tables, is copied unchanged.
AWK_PROG='
function eat(s,   i, c) {
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (qc != "") {
      if (esc) { cur = cur c; esc = 0 }
      else if (c == "\\" && qc == "\"") { cur = cur c; esc = 1 }
      else if (c == qc) { qc = ""; ents[++n] = cur; cur = "" }
      else cur = cur c
    } else if (c == "\"" || c == "\047") { qc = c; cur = "" }
    else if (c == "#") return
    else if (c == "]") { insc = 0; return }
  }
}
function emit(   i, j, dup) {
  if (mode != "add") return
  print "scoop = ["
  for (i = 1; i <= n; i++) {
    if (ents[i] ~ /[\\"\047]/) { bad = 1; return }
    print "  \"" ents[i] "\","
  }
  for (j = 1; j <= na; j++) {
    dup = 0
    for (i = 1; i <= n; i++) if (ents[i] == adds[j]) dup = 1
    if (!dup) print "  \"" adds[j] "\","
  }
  print "]"
}
BEGIN {
  if (mode == "add") while ((getline l < addf) > 0) if (l != "") adds[++na] = l
}
{
  line = $0
  if (insc) { eat(line); if (!insc) emit(); next }
  if (!hdr && line ~ /^[ \t]*scoop[ \t]*=/) {
    seen = 1; insc = 1; rest = line; sub(/^[ \t]*scoop[ \t]*=/, "", rest); eat(rest)
    if (!insc) emit()
    next
  }
  if (!hdr && line ~ /^[ \t]*\[/) {
    hdr = 1
    if (!seen) { seen = 1; emit(); if (mode == "add") print "" }
  }
  if (mode == "add") print line
}
END {
  if (insc) exit 3
  if (bad) exit 4
  if (!seen) { emit(); if (bad) exit 4 }
  if (mode == "list") for (i = 1; i <= n; i++) print ents[i]
}'

log() { printf '%s %s\n' "$(date +%s)" "$1" >> "$LOG"
  [ "$(wc -l < "$LOG" 2>/dev/null)" -gt 200 ] && { tail -n 100 "$LOG" > "$LOG.tmp" && mv -f "$LOG.tmp" "$LOG"; }
  return 0; }

enabled() { [ "$(cat "$FLAG" 2>/dev/null)" != "0" ]; }

list_pkgs() {
  { if [ -n "$OMK_TEST_PM" ]; then cat "$OMK_TEST_PM"; else pm list packages -3 2>/dev/null </dev/null; fi; } |
    sed -n 's/^package://p' | tr -d '\r' | grep -E "$PKG_ERE" | sort -u
}

excluded() { [ -f "$EXCL" ] && grep -qxF "$1" "$EXCL"; }
skipped() { [ -f "$SKIP" ] && grep -qxF "$1" "$SKIP"; }

# Xposed/LSPosed modules do not need OMK (same check as the WebUI button).
is_xposed() {
  if [ -n "$OMK_TEST_XPOSED" ]; then grep -qxF "$1" "$OMK_TEST_XPOSED"; return; fi
  a=$(pm path "$1" 2>/dev/null </dev/null | head -n 1 | cut -d: -f2)
  [ -n "$a" ] && unzip -l "$a" 2>/dev/null </dev/null | grep -qE 'xposed_init|xposed/module.prop'
}

# One look at the installed apps. Returns 1 only when a write failed and should be retried.
scan() {
  mkdir -p "$HOME_DIR/backup" && chmod 700 "$HOME_DIR" "$HOME_DIR/backup" 2>/dev/null
  cur="$HOME_DIR/auto_cur.tmp"; new="$HOME_DIR/auto_new.tmp"; add="$HOME_DIR/auto_add.tmp"; have="$HOME_DIR/auto_have.tmp"
  list_pkgs > "$cur"
  [ -s "$cur" ] || { rm -f "$cur"; return 0; }          # package manager not ready: keep what we know
  if [ ! -f "$KNOWN" ]; then mv -f "$cur" "$KNOWN"; return 0; fi   # first look: only record
  grep -vxFf "$KNOWN" "$cur" > "$new"
  if [ ! -s "$new" ]; then mv -f "$cur" "$KNOWN"; rm -f "$new"; return 0; fi
  if ! enabled || [ ! -f "$INJ" ] || ! command -v awk >/dev/null 2>&1; then
    mv -f "$cur" "$KNOWN"; rm -f "$new"; return 0         # switch off or OMK not started yet: skip them for good
  fi
  awk -v mode=list "$AWK_PROG" "$INJ" > "$have" 2>/dev/null || { mv -f "$cur" "$KNOWN"; rm -f "$new" "$have"; log "! could not read scoop"; return 0; }
  : > "$add"
  while read -r p; do
    [ -n "$p" ] || continue
    excluded "$p" && continue
    skipped "$p" && continue
    grep -qxF "$p" "$have" && continue
    is_xposed "$p" && continue
    echo "$p" >> "$add"
  done < "$new"
  if [ ! -s "$add" ]; then mv -f "$cur" "$KNOWN"; rm -f "$new" "$add" "$have"; return 0; fi

  T="$INJ.incoming.tmp"
  ok=0
  if awk -v mode=add -v addf="$add" "$AWK_PROG" "$INJ" > "$T" 2>/dev/null; then
    # Check the result before it replaces anything: every old and new entry present, same tables.
    awk -v mode=list "$AWK_PROG" "$T" 2>/dev/null | sort -u > "$new"
    cat "$have" "$add" | sort -u > "$new.want"
    if [ -s "$T" ] && cmp -s "$new" "$new.want" &&
       [ "$(grep -c '^[[:space:]]*\[' "$T")" = "$(grep -c '^[[:space:]]*\[' "$INJ")" ]; then ok=1; fi
  fi
  if [ "$ok" = 1 ]; then
    cp "$INJ" "$HOME_DIR/backup/injector.toml.auto.$(date +%Y%m%d-%H%M%S)"
    chmod "$(stat -c %a "$INJ")" "$T" 2>/dev/null
    chown "$(stat -c %u:%g "$INJ")" "$T" 2>/dev/null
    chcon --reference="$INJ" "$T" 2>/dev/null
    if mv -f "$T" "$INJ"; then
      restorecon "$INJ" 2>/dev/null
      while read -r p; do log "$p"; done < "$add"
      ls -1t "$HOME_DIR"/backup/injector.toml.auto.* 2>/dev/null | tail -n +21 | while read -r f; do rm -f "$f"; done
      mv -f "$cur" "$KNOWN"
    else ok=0; fi
  fi
  rm -f "$T" "$new" "$new.want" "$add" "$have"
  if [ "$ok" = 1 ]; then return 0; fi
  rm -f "$cur"; log "! could not update injector.toml"; return 1
}

running() {
  p=$(cat "$PIDF" 2>/dev/null); [ -n "$p" ] || return 1
  kill -0 "$p" 2>/dev/null || return 1
  tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null | grep -q autotarget
}

stop() {
  if running; then kill "$(cat "$PIDF")" 2>/dev/null; fi
  rm -f "$PIDF"
}

# The pid file goes with this monitor only while it still names this monitor. On "restart" the old monitor can be in
# the middle of a look (its TERM is handled once the running command ends) while the new one has already written its
# own pid: removing the file then made the new monitor look stopped, and the next "start" ran a second one.
drop_pid() { [ "$(cat "$PIDF" 2>/dev/null)" = "$$" ] && rm -f "$PIDF"; return 0; }

run() {
  running && exit 0
  mkdir -p "$HOME_DIR" && echo $$ > "$PIDF"
  trap 'drop_pid; exit 0' TERM INT HUP
  [ -n "$OMK_TEST_PKGLIST" ] || until [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ]; do sleep 5; done
  last=""; pw=""; ps=""
  # pif_guard.sh's marker signature (pg_sig, shell built-ins only) is sourced once: a look that finds nothing changed
  # starts no process for it.
  gs="-"; gon=0
  # (PIF_GUARD_LIB is read by the sourced file: it stops after pg_sig)
  # shellcheck disable=SC1090,SC2034
  if [ -f "$GUARD" ]; then PIF_GUARD_LIB=1; . "$GUARD" && gon=1; unset PIF_GUARD_LIB; fi
  # this monitor runs the guard: the Health card tells it from one started by a version without it (pif_guard.sh parts)
  [ "$gon" = 1 ] && echo $$ > "$HOME_DIR/pif_guard.mon"
  while :; do
    [ -f "$MODDIR/disable" ] || [ -f "$MODDIR/remove" ] && { drop_pid; exit 0; }
    m=$(stat -c %Y "$PKGLIST" 2>/dev/null)
    [ -n "$m" ] || m=$(( $(date +%s) / 300 ))           # no package list to watch: look every 5 minutes
    if [ "$m" != "$last" ]; then scan && last="$m"; fi
    # Patch dates that follow PIF: when a file that decides PIF's date (or config.toml) changed since the last look,
    # bring config.toml in step. The first look after the start (boot, hot install) always syncs once.
    if [ -f "$FOLLOW" ] && [ -f "$PSYNC" ]; then
      [ -n "$pw" ] || pw=$(sh "$PSYNC" watch 2>/dev/null)
      s=$(stat -c '%n %i %s %y' $pw 2>/dev/null)
      if [ "$s" != "$ps" ]; then
        sh "$PSYNC" sync monitor >/dev/null 2>&1
        pw=$(sh "$PSYNC" watch 2>/dev/null); ps=$(stat -c '%n %i %s %y' $pw 2>/dev/null)   # its write, and new providers
      fi
    else pw=""; ps=""; fi
    # Play Integrity providers: a marker of an installed provider, or a staged install, changed since the last look (an
    # update from the root manager's module page, among other things). pif_guard.sh compares with the state it
    # recorded and repairs such an update. Once when the monitor starts, then only on a change.
    if [ "$gon" = 1 ]; then
      pg_sig
      if [ "$PG_SIG" != "$gs" ]; then
        case "$(sh "$GUARD" look 2>/dev/null)" in
          *GUARD_RESULT=busy*) gs="-" ;;     # a provider is being installed right now: look again next time
          *) pg_sig; gs=$PG_SIG ;;
        esac
      fi
    fi
    sleep "$INTERVAL" &
    wait $!
  done
}

case "$1" in
  scan) scan ;;
  run) run ;;
  stop) stop ;;
  status) if running; then echo running; else echo stopped; fi ;;
  restart) stop; sh "$0" start ;;
  start|"")
    running && exit 0
    nohup sh "$0" run >/dev/null 2>&1 </dev/null &
    ;;
  *) echo "usage: autotarget.sh start|stop|restart|status|scan|run" >&2; exit 2 ;;
esac
exit 0
