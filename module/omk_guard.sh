#!/system/bin/sh
# Config guard: keeps OMK's injector.toml acceptable to the original Oh My Keymint.
#
# The original OMK rejects the WHOLE injector.toml for one setting it does not document (its docs: "an unknown field,
# a syntax error, or an unsupported future version leaves OMK request routing disabled"). Then no app goes through OMK:
# they all get the phone's real attestation (unlocked bootloader in detectors, Play Integrity BASIC only), while OMK
# itself looks healthy. Settings left behind by a fork (e.g. [filter.system_app_contexts],
# [main].attestation_generation_delay_ms) do exactly that after a switch back to the original.
#
#   check   GUARD_STATE=ok|fixable|fork|missing|noconfig, GUARD_UNKNOWN=<the settings OMK would reject, space separated>,
#           GUARD_LOG=<OMK's last "config failed" log line, if any>
#   fix     only for the original OMK: removes those settings (a backup goes to Tools > Backups first), then restarts
#           OMK's injector, Play Store and Play services, so it applies without a reboot. GUARD_FIXED=<what went>.
#   auto    at boot (service.sh) and at every install of this addon: "fix" with the original OMK, "sync" with a fork;
#           a line in guard.log for each change
#   restore puts the saved fork settings back (only with a fork running; what the file has already stays as it is)
#   forget  deletes the saved fork settings
#
# Going back to a fork: what "fix" removes is a fork's own settings, so they are kept (FS below) for when the user goes
# back. With a fork, "sync" (at boot and install) then:
#   - settings saved from THIS same fork (same author and update source) and not put back yet: puts them back by itself
#     (the fork wrote them, so it accepts them) and restarts its injector, Play Store and Play services;
#   - saved from another fork, or one this addon never saw: leaves them, and the Health card offers Restore or Forget;
#   - nothing owed: remembers this fork's own settings as they are now, so they are kept even when another OMK, not
#     this guard, changes the file later.
# Put back is "merge": only settings the file does not have are added, nothing the fork has now is overwritten.
# FS is outside this addon's folder: removing the addon while settings are still owed keeps them (no secrets in there:
# app lists and switches only); uninstall.sh puts them back itself when a fork is running then.
#
# Never touches config.toml (it holds OMK's secret seeds) and never removes anything of a fork (a fork may have its own
# settings). The list below is OMK's documented injector.toml (docs/CONFIGURATION.md of qwq233/OhMyKeymint).
ADB="${OMK_TEST_ADB:-/data/adb}"
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
INJ="$CFGDIR/injector.toml"
HOME_DIR="$ADB/omk_control"
BK="$HOME_DIR/backup"
FS_DIR="$ADB/omk_fork_settings"
FS="$FS_DIR/injector.toml"      # the fork's own settings, as a TOML fragment (only what the original OMK rejects)
FSI="$FS_DIR/info"              # FORK_ID, FORK_NAME, SAVED (date), PENDING (1 = removed and not put back yet)
D="${0%/*}"; [ "$D" = "$0" ] && D=.
[ -f "$D/omk_check.sh" ] || D="$ADB/modules/omk_control"

allowed() {  # section key
  case "$1|$2" in
    "|version"|"|scoop") return 0 ;;
    "main|enabled"|"main|log_level") return 0 ;;
    "filter|enabled"|"filter|deny_packages"|"filter|block_android_package"|"filter|allow_unknown_package") return 0 ;;
    "intercept|get_security_level"|"intercept|get_key_entry"|"intercept|update_subcomponent"|"intercept|list_entries"|\
    "intercept|delete_key"|"intercept|grant"|"intercept|ungrant"|"intercept|get_number_of_entries"|\
    "intercept|list_entries_batched"|"intercept|get_supplementary_attestation_info") return 0 ;;
  esac
  return 1
}

# scan FILE OUT: writes the file without the rejected settings to OUT (comments, scoop and every allowed line as they
# are) and prints what it left out, one per line ([section] for a whole table, section.key for one setting)
scan() {
  sec=""; skip=0; in_arr=0; arr_keep=1
  : > "$2"
  while IFS= read -r line || [ -n "$line" ]; do
    t=$(printf '%s' "$line" | sed 's/^[[:space:]]*//')
    if [ $in_arr = 1 ]; then
      [ $arr_keep = 1 ] && printf '%s\n' "$line" >> "$2"
      case "$t" in "]"*) in_arr=0 ;; esac
      continue
    fi
    case "$t" in
      "["*)
        sec=$(printf '%s' "$t" | sed 's/^\[\([^]]*\)\].*/\1/; s/[[:space:]]//g')
        case "$sec" in main|filter|intercept) skip=0; printf '%s\n' "$line" >> "$2" ;; *) skip=1; echo "[$sec]" ;; esac
        continue ;;
      ""|"#"*) [ $skip = 0 ] && printf '%s\n' "$line" >> "$2"; continue ;;
    esac
    [ $skip = 1 ] && continue
    key=$(printf '%s' "$t" | sed 's/[[:space:]]*=.*//; s/^"//; s/"$//')
    keep=1; allowed "$sec" "$key" || { keep=0; echo "${sec:+$sec.}$key"; }
    v=$(printf '%s' "$t" | sed 's/^[^=]*=[[:space:]]*//; s/#.*$//')
    case "$v" in "["*) case "$v" in *"]"*) ;; *) in_arr=1; arr_keep=$keep ;; esac ;; esac
    [ $keep = 1 ] && printf '%s\n' "$line" >> "$2"
  done < "$1"
}

hdr() { printf '%s' "$1" | sed 's/^\[\([^]]*\)\].*/\1/; s/[[:space:]]//g'; }
keyof() { printf '%s' "$1" | sed 's/[[:space:]]*=.*//; s/^"//; s/"$//'; }
opens_arr() {  # a value that starts an array and does not close it on the same line
  _v=$(printf '%s' "$1" | sed 's/^[^=]*=[[:space:]]*//; s/#.*$//')
  case "$_v" in "["*) case "$_v" in *"]"*) return 1 ;; *) return 0 ;; esac ;; esac
  return 1
}
# keys FILE: "section|key" for every setting in FILE
keys() {
  _s=""; _a=0
  while IFS= read -r _l || [ -n "$_l" ]; do
    _t=$(printf '%s' "$_l" | sed 's/^[[:space:]]*//')
    if [ $_a = 1 ]; then case "$_t" in "]"*) _a=0 ;; esac; continue; fi
    case "$_t" in "["*) _s=$(hdr "$_t"); continue ;; ""|"#"*) continue ;; esac
    printf '%s|%s\n' "$_s" "$(keyof "$_t")"
    opens_arr "$_t" && _a=1
  done < "$1"
  return 0
}
# rejected FILE OUT: only what the original OMK rejects, as a TOML fragment (the opposite of scan)
rejected() {
  sec=""; skip=0; in_arr=0; arr_keep=0; hd=""
  : > "$2"
  while IFS= read -r line || [ -n "$line" ]; do
    t=$(printf '%s' "$line" | sed 's/^[[:space:]]*//')
    if [ $in_arr = 1 ]; then
      [ $arr_keep = 0 ] && printf '%s\n' "$line" >> "$2"
      case "$t" in "]"*) in_arr=0 ;; esac
      continue
    fi
    case "$t" in
      "["*) sec=$(hdr "$t"); hd=""
            case "$sec" in main|filter|intercept) skip=0 ;; *) skip=1; printf '[%s]\n' "$sec" >> "$2" ;; esac
            continue ;;
      ""|"#"*) continue ;;
    esac
    key=$(keyof "$t"); keep=1
    if [ $skip = 1 ] || ! allowed "$sec" "$key"; then
      keep=0
      if [ $skip = 0 ] && [ -n "$sec" ] && [ -z "$hd" ]; then printf '[%s]\n' "$sec" >> "$2"; hd=1; fi
      printf '%s\n' "$line" >> "$2"
    fi
    opens_arr "$t" && { in_arr=1; arr_keep=$keep; }
  done < "$1"
  return 0
}
# merge TARGET SOURCE OUT: TARGET with every setting of SOURCE that TARGET does not have (in its own table, or the
# table added at the end); prints what was added, one per line
merge() {
  W="$TMPD/.guard_merge"; rm -rf "$W"; mkdir -p "$W" || return 1
  keys "$1" > "$W/have"; : > "$W/idx"; : > "$W/done"; : > "$W/added"
  n=0; sec=""; in_arr=0; cur=/dev/null
  while IFS= read -r line || [ -n "$line" ]; do
    t=$(printf '%s' "$line" | sed 's/^[[:space:]]*//')
    if [ $in_arr = 1 ]; then printf '%s\n' "$line" >> "$cur"; case "$t" in "]"*) in_arr=0 ;; esac; continue; fi
    case "$t" in "["*) sec=$(hdr "$t"); continue ;; ""|"#"*) continue ;; esac
    k=$(keyof "$t")
    if grep -qxF "$sec|$k" "$W/have"; then cur=/dev/null
    else n=$((n + 1)); cur="$W/e.$n"; : > "$cur"; printf '%s|%s|%s\n' "$n" "$sec" "$k" >> "$W/idx"; fi
    printf '%s\n' "$line" >> "$cur"
    opens_arr "$t" && in_arr=1
  done < "$2"
  flush() {  # the settings owed to table $1
    while IFS='|' read -r _i _s _k; do
      [ "$_s" = "$1" ] || continue
      grep -qx "$_i" "$W/done" && continue
      cat "$W/e.$_i"; echo "$_i" >> "$W/done"; echo "${_s:+$_s.}$_k" >> "$W/added"
    done < "$W/idx"
  }
  : > "$3"; sec=""; in_arr=0
  while IFS= read -r line || [ -n "$line" ]; do
    t=$(printf '%s' "$line" | sed 's/^[[:space:]]*//')
    if [ $in_arr = 0 ]; then
      case "$t" in
        "["*) flush "$sec" >> "$3"; sec=$(hdr "$t") ;;
        ""|"#"*) ;;
        *) opens_arr "$t" && in_arr=1 ;;
      esac
    else case "$t" in "]"*) in_arr=0 ;; esac; fi
    printf '%s\n' "$line" >> "$3"
  done < "$1"
  flush "$sec" >> "$3"
  # tables the file does not have at all
  last="-"
  while IFS='|' read -r _i _s _k; do
    grep -qx "$_i" "$W/done" && continue
    [ "$_s" != "$last" ] && { printf '\n[%s]\n' "$_s" >> "$3"; last="$_s"; }
    cat "$W/e.$_i" >> "$3"; echo "$_i" >> "$W/done"; echo "${_s:+$_s.}$_k" >> "$W/added"
  done < "$W/idx"
  cat "$W/added"; rm -rf "$W"
  return 0
}

info_get() { sed -n "s/^$1=//p" "$FSI" 2>/dev/null | head -n 1; }
info_set() {  # FORK_ID FORK_NAME PENDING
  mkdir -p "$FS_DIR" && chmod 700 "$FS_DIR" 2>/dev/null
  printf 'FORK_ID=%s\nFORK_NAME=%s\nSAVED=%s\nPENDING=%s\n' "$1" "$2" "$(date '+%Y-%m-%d %H:%M')" "$3" > "$FSI"
}
saved_n() { [ -s "$FS" ] && keys "$FS" | grep -c . || echo 0; }
OMK_INFO=""
omk_info() { [ -n "$OMK_INFO" ] || OMK_INFO=$(sh "$D/omk_check.sh" 2>/dev/null); }
omk_state() { omk_info; printf '%s\n' "$OMK_INFO" | sed -n 's/^OMK_STATE=//p' | head -n 1; }
fork_id() { omk_info; printf '%s|%s' "$(printf '%s\n' "$OMK_INFO" | sed -n 's/^OMK_AUTHOR=//p')" "$(printf '%s\n' "$OMK_INFO" | sed -n 's/^OMK_UPDATE_JSON=//p')"; }
fork_name() { omk_info; printf '%s %s' "$(printf '%s\n' "$OMK_INFO" | sed -n 's/^OMK_AUTHOR=//p')" "$(printf '%s\n' "$OMK_INFO" | sed -n 's/^OMK_VERSION=//p')" | sed 's/^ *//; s/ *$//'; }
glog() {
  mkdir -p "$HOME_DIR"
  echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$HOME_DIR/guard.log"
  tail -n 20 "$HOME_DIR/guard.log" > "$HOME_DIR/guard.log.tmp" && mv -f "$HOME_DIR/guard.log.tmp" "$HOME_DIR/guard.log"
}
last_log_error() {
  grep -h -i 'inject::config' "$CFGDIR"/logs/injector.log 2>/dev/null | grep -i -E 'fail|error' | tail -n 1 | cut -c1-200
}
# restart what reads the file and what caches attestation results: OMK's injector, Play Store, Play services
restart_all() {
  mkdir -p "$ADB/omk" 2>/dev/null && touch "$ADB/omk/restart.injector" 2>/dev/null
  [ -n "$OMK_TEST_ADB" ] && return 0
  am force-stop com.android.vending >/dev/null 2>&1
  killall com.google.android.gms.unstable >/dev/null 2>&1 || pkill -f com.google.android.gms.unstable >/dev/null 2>&1
  am force-stop com.google.android.gms >/dev/null 2>&1
  return 0
}

TMPD="${OMK_TEST_TMP:-$HOME_DIR}"
TMP="$TMPD/.guard_inj.tmp"
check() {
  st=$(omk_state)
  n=$(saved_n)
  echo "GUARD_SAVED=$n"
  if [ "$n" -gt 0 ]; then
    echo "GUARD_SAVED_FROM=$(info_get FORK_NAME)"
    echo "GUARD_SAVED_ON=$(info_get SAVED)"
    echo "GUARD_PENDING=$(info_get PENDING)"
  fi
  case "$st" in
    ''|missing) echo "GUARD_STATE=missing"; return 0 ;;
    fork|unverified) echo "GUARD_STATE=fork"; return 0 ;;
  esac
  [ -r "$INJ" ] || { echo "GUARD_STATE=noconfig"; return 0; }
  mkdir -p "${TMP%/*}" 2>/dev/null
  bad=$(scan "$INJ" "$TMP" | tr '\n' ' ' | sed 's/ $//')
  rm -f "$TMP"
  if [ -n "$bad" ]; then echo "GUARD_STATE=fixable"; else echo "GUARD_STATE=ok"; fi
  echo "GUARD_UNKNOWN=$bad"
  echo "GUARD_LOG=$(last_log_error)"
}

fix() {
  st=$(omk_state)
  case "$st" in
    ok) ;;
    fork|unverified) echo "GUARD_FIXED="; echo "GUARD_RESULT=fork"; return 0 ;;
    *) echo "GUARD_RESULT=missing"; return 1 ;;
  esac
  [ -r "$INJ" ] || { echo "GUARD_RESULT=noconfig"; return 1; }
  mkdir -p "${TMP%/*}" 2>/dev/null
  bad=$(scan "$INJ" "$TMP" | tr '\n' ' ' | sed 's/ $//')
  if [ -z "$bad" ]; then rm -f "$TMP"; echo "GUARD_FIXED="; echo "GUARD_RESULT=ok"; return 0; fi
  # the backup is named like the WebUI's, so it shows in Tools > Backups and can be restored there
  mkdir -p "$BK" && chmod 700 "$HOME_DIR" "$BK" 2>/dev/null
  cp "$INJ" "$BK/injector.toml.$(date -u +%Y-%m-%dT%H-%M-%S-000Z)" || { rm -f "$TMP"; echo "GUARD_RESULT=nobackup"; return 1; }
  # the fork's own settings, for when the user goes back to it (from which fork: the last one this guard saw)
  mkdir -p "$FS_DIR" && chmod 700 "$FS_DIR" 2>/dev/null
  if rejected "$INJ" "$FS.new" && [ -s "$FS.new" ]; then
    mv -f "$FS.new" "$FS"; info_set "$(info_get FORK_ID)" "$(info_get FORK_NAME)" 1
  else rm -f "$FS.new"; fi
  # into the existing file: its owner, mode and SELinux label stay as OMK needs them
  cat "$TMP" > "$INJ" || { rm -f "$TMP"; echo "GUARD_RESULT=failed"; return 1; }
  rm -f "$TMP"
  restart_all
  echo "GUARD_FIXED=$bad"
  echo "GUARD_RESULT=ok"
}

# restore [any]: the saved settings back into a fork's injector.toml. Without "any", only when saved from this same fork.
restore() {
  case "$(omk_state)" in fork|unverified) ;; *) echo "GUARD_RESULT=notfork"; return 1 ;; esac
  [ -s "$FS" ] || { echo "GUARD_RESTORED="; echo "GUARD_RESULT=nothing"; return 0; }
  [ "$1" = any ] || [ "$(info_get FORK_ID)" = "$(fork_id)" ] || { echo "GUARD_RESTORED="; echo "GUARD_RESULT=other"; return 0; }
  [ -r "$INJ" ] || { echo "GUARD_RESULT=noconfig"; return 1; }
  mkdir -p "$TMPD" "$BK" && chmod 700 "$HOME_DIR" "$BK" 2>/dev/null
  added=$(merge "$INJ" "$FS" "$TMP" | tr '\n' ' ' | sed 's/ $//')
  if [ -n "$added" ]; then
    cp "$INJ" "$BK/injector.toml.$(date -u +%Y-%m-%dT%H-%M-%S-000Z)" || { rm -f "$TMP"; echo "GUARD_RESULT=nobackup"; return 1; }
    cat "$TMP" > "$INJ" || { rm -f "$TMP"; echo "GUARD_RESULT=failed"; return 1; }
    restart_all
  fi
  rm -f "$TMP"
  info_set "$(fork_id)" "$(fork_name)" 0
  echo "GUARD_RESTORED=$added"; echo "GUARD_RESULT=ok"
}
# sync: what a running fork gets at boot and install (see the top)
sync() {
  if [ "$(info_get PENDING)" = 1 ] && [ -s "$FS" ]; then
    r=$(restore)
    a=$(printf '%s\n' "$r" | sed -n 's/^GUARD_RESTORED=//p')
    [ -n "$a" ] && glog "put back the settings of $(fork_name) (saved when the original OMK was in use):$a"
    printf '%s\n' "$r"
    return 0
  fi
  # nothing owed: remember this fork's own settings as they are now
  [ -r "$INJ" ] || return 0
  mkdir -p "$FS_DIR" && chmod 700 "$FS_DIR" 2>/dev/null
  rejected "$INJ" "$FS.new"
  if [ -s "$FS.new" ]; then mv -f "$FS.new" "$FS"; else rm -f "$FS.new" "$FS"; fi
  info_set "$(fork_id)" "$(fork_name)" 0
  echo "GUARD_RESULT=synced"
}

case "$1" in
  check) check ;;
  fix) fix ;;
  restore) restore any || exit 1 ;;
  forget) rm -rf "$FS_DIR"; echo "GUARD_RESULT=ok" ;;
  auto|boot)
    case "$(omk_state)" in
      fork|unverified) sync ;;
      ok)
        r=$(fix 2>&1)
        f=$(printf '%s\n' "$r" | sed -n 's/^GUARD_FIXED=//p')
        [ -n "$f" ] && glog "removed from injector.toml (OMK rejects them, kept for going back to the fork):$f"
        printf '%s\n' "$r" ;;
      *) echo "GUARD_RESULT=missing" ;;
    esac ;;
  # what uninstall.sh does: with the same fork running, its settings go back; otherwise they stay kept (FS_DIR is not
  # in this addon's folder), for this addon to offer when it is installed again
  uninstall)
    case "$(omk_state)" in fork|unverified) [ "$(info_get PENDING)" = 1 ] && restore ;; esac
    [ "$(info_get PENDING)" = 1 ] || rm -rf "$FS_DIR" ;;
  keys) [ -f "$2" ] || exit 2; keys "$2" ;;                                 # used by omk_saved.sh
  rejected) [ -f "$2" ] && [ -n "$3" ] || exit 2; rejected "$2" "$3" ;;     # used by the tests
  merge) [ -f "$2" ] && [ -f "$3" ] && [ -n "$4" ] || exit 2; TMPD="${4%/*}"; merge "$2" "$3" "$4" ;;  # tests
  scan) [ -f "$2" ] && [ -n "$3" ] || { echo "usage: omk_guard.sh scan FILE OUT"; exit 2; }; scan "$2" "$3" ;;  # used by the tests
  *) echo "usage: omk_guard.sh check|fix|auto|restore|forget|uninstall"; exit 2 ;;
esac
exit 0
