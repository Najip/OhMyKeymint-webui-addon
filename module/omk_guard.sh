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
#   boot    service.sh, once the phone has started: "fix" when needed, with a line in guard.log
#
# Never touches config.toml (it holds OMK's secret seeds) and never anything of a fork (a fork may have its own
# settings). The list below is OMK's documented injector.toml (docs/CONFIGURATION.md of qwq233/OhMyKeymint).
ADB="${OMK_TEST_ADB:-/data/adb}"
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
INJ="$CFGDIR/injector.toml"
HOME_DIR="$ADB/omk_control"
BK="$HOME_DIR/backup"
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
# Per line it uses shell built-ins only: the target list (scoop) is one line per app, and a sed per line made this
# take seconds on an older phone with many targets (it runs at boot, at install and in the Health check). Only a table
# header, a few per file, still goes through sed. The output file is opened once (fd 3), not once per line.
_WS=$(printf ' \t\r\v\f')   # what sed's [[:space:]] matches on a line
# One line out. printf is a separate program in Android's own shell (mksh, the WebUI's shell), started once per call;
# its print is built in. Every other shell here (busybox ash, dash) has printf built in.
if [ -n "$KSH_VERSION" ]; then putl() { print -r -- "$1"; }; else putl() { printf '%s\n' "$1"; }; fi
# Count net '[' minus ']' outside quotes and before '#'. Sets _AD.
arr_delta() {
  _AD=0; _q=""; _e=0; _s=$1
  while [ -n "$_s" ]; do
    _c=${_s%"${_s#?}"}; _s=${_s#?}
    if [ -n "$_q" ]; then
      if [ $_e -eq 1 ]; then _e=0
      elif [ "$_q" = '"' ] && [ "$_c" = '\' ]; then _e=1
      elif [ "$_c" = "$_q" ]; then _q=""; fi
    else
      case "$_c" in
        '"'|"'") _q=$_c ;;
        '#') break ;;
        '[') _AD=$((_AD + 1)) ;;
        ']') _AD=$((_AD - 1)) ;;
      esac
    fi
  done
}
scan() {
  sec=""; skip=0; in_arr=0; arr_keep=1
  while IFS= read -r line || [ -n "$line" ]; do
    t=${line#"${line%%[!$_WS]*}"}                       # without the blanks in front
    if [ $in_arr -gt 0 ]; then
      [ $arr_keep = 1 ] && putl "$line" >&3
      case "$t" in *[\[\]]*) arr_delta "$t"; in_arr=$((in_arr + _AD)); [ $in_arr -lt 0 ] && in_arr=0 ;; esac
      continue
    fi
    case "$t" in
      "["*)
        sec=$(printf '%s' "$t" | sed 's/^\[\([^]]*\)\].*/\1/; s/[[:space:]]//g')
        case "$sec" in main|filter|intercept) skip=0; putl "$line" >&3 ;; *) skip=1; echo "[$sec]" ;; esac
        continue ;;
      ""|"#"*) [ $skip = 0 ] && putl "$line" >&3; continue ;;
    esac
    [ $skip = 1 ] && continue
    # the key: up to the first "=" without the blanks before it, then without its quotes
    key=${t%%=*}
    case "$t" in *=*) key=${key%"${key##*[!$_WS]}"} ;; esac
    key=${key#\"}; key=${key%\"}
    keep=1; allowed "$sec" "$key" || { keep=0; echo "${sec:+$sec.}$key"; }
    # the value: after the first "=" and its blanks
    case "$t" in *=*) v=${t#*=}; v=${v#"${v%%[!$_WS]*}"} ;; *) v=$t ;; esac
    case "$v" in "["*) arr_delta "$v"; if [ $_AD -gt 0 ]; then in_arr=$_AD; arr_keep=$keep; fi ;; esac
    [ $keep = 1 ] && putl "$line" >&3
  done 3> "$2" < "$1"
}

omk_state() { sh "$D/omk_check.sh" 2>/dev/null | sed -n 's/^OMK_STATE=//p' | head -n 1; }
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

TMP="${OMK_TEST_TMP:-$HOME_DIR}/.guard_inj.$$.tmp"
check() {
  st=$(omk_state)
  case "$st" in
    ''|missing) echo "GUARD_STATE=missing"; return 0 ;;
    fork|unverified) echo "GUARD_STATE=fork"; return 0 ;;
  esac
  [ -r "$INJ" ] || { echo "GUARD_STATE=noconfig"; return 0; }
  bad=$(scan "$INJ" /dev/null | tr '\n' ' ' | sed 's/ $//')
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
  [ -s "$TMP" ] || { rm -f "$TMP"; echo "GUARD_RESULT=failed"; return 1; }
  # the backup is named like the WebUI's, so it shows in Tools > Backups and can be restored there
  mkdir -p "$BK" && chmod 700 "$HOME_DIR" "$BK" 2>/dev/null
  _bk="$BK/injector.toml.$(date -u +%Y-%m-%dT%H-%M-%S-000Z)"
  cp "$INJ" "$_bk" || { rm -f "$TMP"; echo "GUARD_RESULT=nobackup"; return 1; }
  # into the existing file: its owner, mode and SELinux label stay as OMK needs them
  if ! cat "$TMP" > "$INJ"; then
    cat "$_bk" > "$INJ" 2>/dev/null
    rm -f "$TMP"; echo "GUARD_RESULT=failed"; return 1
  fi
  rm -f "$TMP"
  restart_all
  echo "GUARD_FIXED=$bad"
  echo "GUARD_RESULT=ok"
}

case "$1" in
  check) check ;;
  fix) fix ;;
  boot)
    r=$(fix 2>&1)
    f=$(printf '%s\n' "$r" | sed -n 's/^GUARD_FIXED=//p')
    if [ -n "$f" ]; then
      mkdir -p "$HOME_DIR"
      echo "$(date '+%Y-%m-%d %H:%M:%S') removed from injector.toml (OMK rejects them):$f" >> "$HOME_DIR/guard.log"
      tail -n 20 "$HOME_DIR/guard.log" > "$HOME_DIR/guard.log.$$.tmp" && mv -f "$HOME_DIR/guard.log.$$.tmp" "$HOME_DIR/guard.log" || rm -f "$HOME_DIR/guard.log.$$.tmp"
    fi
    printf '%s\n' "$r" ;;
  scan) [ -f "$2" ] && [ -n "$3" ] || { echo "usage: omk_guard.sh scan FILE OUT"; exit 2; }; scan "$2" "$3" ;;  # used by the tests
  *) echo "usage: omk_guard.sh check|fix|boot"; exit 2 ;;
esac
exit 0
