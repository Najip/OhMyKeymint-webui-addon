#!/system/bin/sh
# Keeps OhMyKeymint's patch dates on the date the Play Integrity provider spoofs, for each patch field of the Trust tab
# whose choice is "PIF" (security_patch, os_patchlevel, vendor_patchlevel, boot_patchlevel in config.toml's [trust]).
#
# The provider puts its date into the Build fields and properties Play services reads, and OMK puts its own into the key
# attestation: the two have to agree. A provider gets a new date every time a new print is fetched (its WebUI, its
# action button, an update), so a date picked once goes stale. Play Integrity Fork's own autopif4.sh leaves OMK to be
# set by hand ("Oh My KeyMint must be configured manually"); this is that, done for you. Where the date comes from is
# pif_check.sh's business (PIF_PATCH: the provider at work, from the file that provider reads).
#
#   set [key...]  the WebUI, right after a save: these keys follow PIF from now on (no key: none does). Each one's date
#                 in config.toml now is recorded as the last one written. Prints PATCH_FOLLOW=<keys>
#   sync [why]    write PIF's date into every following key that has another one. Prints PATCH_RESULT=
#                   synced     at least one key had another date and has PIF's now (backup in Tools > Backups first)
#                   same       every following key already has PIF's date
#                   off        no key follows PIF
#                   nopif      PIF has no date to follow now (none installed, or its print sets none): left as it is
#                   noconfig   OMK has not made its config.toml yet: nothing written, tried again on the next change
#                   odd        a following key is missing or not a plain value this script knows: that key is left alone
#                   elsewhere  a following key holds a date this addon did not write (another tool, a restored backup,
#                              an edit by hand): that choice is kept, and that key no longer follows PIF
#                   failed     config.toml could not be written; it is as it was
#                 then PATCH_DATE=, PATCH_FROM= (provider id), PATCH_KEYS= (keys changed), PATCH_STOPPED= (keys let go)
#   state         PATCH_FOLLOW=<keys>, then PATCH_LAST_<key>=<the date written last> for each
#   watch         the files whose change can change PIF's date, plus config.toml, on one line (the new-app monitor,
#                 autotarget.sh, compares their times on every look while a key follows PIF, and runs "sync" on a change)
#
# Like keepkeys.sh, the only thing this ever changes in config.toml is the quoted value of these keys inside [trust]:
# every other line, comment and line end is copied as it is, the secret seeds are never shown, and nothing is added.
ADB="${OMK_TEST_ADB:-/data/adb}"
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
CFG="$CFGDIR/config.toml"
HOME_DIR="$ADB/omk_control"
BK="$HOME_DIR/backup"
FOLLOW="$HOME_DIR/patch_follow"       # one key=YYYY-MM-DD line per key that follows PIF (the date written last)
LOG="$HOME_DIR/patch_sync.log"
LOCK="$HOME_DIR/.patch_sync.lock"
D="${0%/*}"
KEYS="security_patch os_patchlevel vendor_patchlevel boot_patchlevel"
CR=$(printf '\r')

known() { case " $KEYS " in *" $1 "*) return 0 ;; esac; return 1; }
# A date OMK takes (its is_security_patch_date): YYYY-MM-DD with a real month and day.
is_date() {
  case "$1" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;; *) return 1 ;; esac
  case "${1#*-}" in 0[1-9]-*|1[0-2]-*) ;; *) return 1 ;; esac
  case "${1##*-}" in 0[1-9]|[12][0-9]|3[01]) return 0 ;; esac
  return 1
}

# walk FILE [OUT]: reads config.toml line by line with shell built-ins only. For each key of $KEYS inside exactly
# [trust] it sets V_<key> (the value without its quotes) and S_<key>: ok | absent | odd (not one quoted plain value, or
# the key twice). With OUT it also writes the file there, every line as it is, except that the value of each key named
# in $CHG becomes $NEW, inside the same quotes, with whatever followed it kept.
walk() {
  for _k in $KEYS; do eval "V_$_k=''; S_$_k=absent; H_$_k=0"; done
  _in=0
  [ -n "$2" ] && : > "$2"
  while IFS= read -r _l || [ -n "$_l" ]; do
    _out=$_l
    _t=${_l%"$CR"}
    _t=${_t#"${_t%%[! 	]*}"}             # without the blanks in front
    case "$_t" in
      "["*)                               # a table header: only exactly [trust] counts
        _h=${_t%%#*}; _h=${_h%"${_h##*[! 	]}"}
        if [ "$_h" = "[trust]" ]; then _in=1; else _in=0; fi ;;
      *=*)
        if [ "$_in" = 1 ]; then
          _k=${_t%%=*}; _k=${_k%"${_k##*[! 	]}"}
          if known "$_k"; then
            eval "H_$_k=\$((H_$_k + 1))"
            _post=${_l#*=}                              # after the "=", as in the file
            _v=${_post#"${_post%%[! 	]*}"}             # the value, with whatever follows it
            _lead=${_post%"$_v"}
            _q=""; case "$_v" in \"*) _q='"' ;; \'*) _q="'" ;; esac
            _rest=${_v#?}
            case "$_rest" in *"$_q"*) ;; *) _q="" ;; esac
            _st=odd
            if [ -n "$_q" ]; then
              _val=${_rest%%"$_q"*}; _tail=${_rest#*"$_q"}
              case "$_val" in
                auto|latest) _st=ok ;;
                *) if is_date "$_val"; then _st=ok
                   elif [ "$_k" = boot_patchlevel ]; then case "$_val" in ''|*[!0-9]*) ;; *) [ "${#_val}" -le 10 ] && _st=ok ;; esac; fi ;;
              esac
              if [ "$_st" = ok ]; then
                eval "V_$_k=\$_val"
                case " $CHG " in *" $_k "*) [ -n "$2" ] && _out="${_l%%=*}=${_lead}${_q}${NEW}${_q}${_tail}" ;; esac
              fi
            fi
            eval "S_$_k=\$_st"
          fi
        fi ;;
    esac
    [ -n "$2" ] && printf '%s\n' "$_out" >> "$2"
  done < "$1"
  for _k in $KEYS; do eval "[ \"\$H_$_k\" -gt 1 ] && S_$_k=odd"; done   # twice in one table is not valid TOML
  return 0
}

logline() {
  mkdir -p "$HOME_DIR" 2>/dev/null
  echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOG"
  [ "$(wc -l < "$LOG" 2>/dev/null)" -gt 30 ] && { tail -n 20 "$LOG" > "$LOG.tmp" && mv -f "$LOG.tmp" "$LOG"; }
  [ -f "$D/debuglog.sh" ] && sh "$D/debuglog.sh" log PATCH "$1" >/dev/null 2>&1
  return 0
}

# One run at a time: the WebUI and the monitor can both get here, and each reads what the other writes.
lock() {
  mkdir -p "$HOME_DIR" 2>/dev/null; chmod 700 "$HOME_DIR" 2>/dev/null
  _n=0
  until mkdir "$LOCK" 2>/dev/null; do
    _p=$(cat "$LOCK/pid" 2>/dev/null)
    # left by a run that is gone (killed, or the phone restarted while it ran), or held for too long
    if { [ -n "$_p" ] && ! kill -0 "$_p" 2>/dev/null; } || [ "$_n" -gt 40 ]; then rm -rf "$LOCK"; _n=0; continue; fi
    _n=$((_n + 1)); sleep 0.25 2>/dev/null || sleep 1
  done
  echo $$ > "$LOCK/pid"
  trap 'rm -rf "$LOCK"' EXIT
  trap 'rm -rf "$LOCK"; exit 1' HUP INT TERM PIPE
}

# the follow file, as "key=date" lines of known keys
following() {
  [ -f "$FOLLOW" ] || return 0
  while IFS= read -r _l || [ -n "$_l" ]; do
    _l=${_l%"$CR"}; _k=${_l%%=*}
    case "$_l" in *=*) known "$_k" && printf '%s\n' "$_l" ;; esac
  done < "$FOLLOW"
}
write_follow() {   # lines...
  if [ -z "$1" ]; then rm -f "$FOLLOW"; return 0; fi
  printf '%s\n' "$1" > "$FOLLOW.tmp" && chmod 600 "$FOLLOW.tmp" 2>/dev/null && mv -f "$FOLLOW.tmp" "$FOLLOW"
}

# Write $NEW into the keys of $CHG: a backup first, then into the existing file (keepkeys.sh explains why), checked.
write_cfg() {
  _tmp="$HOME_DIR/.patch_sync.$$.tmp"
  mkdir -p "$BK" 2>/dev/null; chmod 700 "$HOME_DIR" "$BK" 2>/dev/null
  # the copy holds OMK's secrets for a moment: readable by root only, in a folder only root can enter
  ( umask 077; : > "$_tmp" ) 2>/dev/null
  walk "$CFG" "$_tmp"
  walk "$_tmp"
  _alt=$(echo $CHG | sed 's/ /|/g')
  _ok=1
  for _k in $CHG; do eval "[ \"\$S_$_k\" = ok ] && [ \"\$V_$_k\" = \"\$NEW\" ]" || _ok=0; done   # the copy has the new dates
  # nothing else differs, and the copy is not shorter (it is written over the old text: see keepkeys.sh)
  if [ "$_ok" != 1 ] || [ ! -s "$_tmp" ] ||
     [ "$(grep -v -E "^[[:space:]]*($_alt)[[:space:]]*=" "$CFG" 2>/dev/null)" != "$(grep -v -E "^[[:space:]]*($_alt)[[:space:]]*=" "$_tmp" 2>/dev/null)" ] ||
     [ "$(grep -c -E "^[[:space:]]*($_alt)[[:space:]]*=" "$CFG" 2>/dev/null)" != "$(grep -c -E "^[[:space:]]*($_alt)[[:space:]]*=" "$_tmp" 2>/dev/null)" ] ||
     [ "$(wc -c < "$_tmp")" -lt "$(wc -c < "$CFG")" ]; then
    rm -f "$_tmp"; return 1
  fi
  # named like the WebUI's backups, so it shows in Tools > Backups and can be restored there; the newest 20 are kept
  _bk="$BK/config.toml.$(date -u +%Y-%m-%dT%H-%M-%S-000Z)"
  cp "$CFG" "$_bk" 2>/dev/null && [ -s "$_bk" ] || { rm -f "$_tmp" "$_bk"; return 1; }
  chmod 600 "$_bk" 2>/dev/null
  ls -1t "$BK" 2>/dev/null | grep '^config\.toml\.' | tail -n +21 | while read -r _o; do rm -f "$BK/$_o"; done
  cat "$_tmp" 1<> "$CFG" 2>/dev/null
  if [ "$(cat "$CFG" 2>/dev/null)" != "$(cat "$_tmp" 2>/dev/null)" ]; then
    cat "$_bk" > "$CFG" 2>/dev/null     # put the file back exactly as it was
    rm -f "$_tmp"; return 1
  fi
  rm -f "$_tmp"
  return 0
}

sync() {
  why=${1:-sync}
  lines=$(following)
  [ -n "$lines" ] || { rm -f "$FOLLOW"; echo "PATCH_RESULT=off"; return 0; }
  [ -r "$CFG" ] || { echo "PATCH_RESULT=noconfig"; return 0; }
  P=$(sh "$D/pif_check.sh" 2>/dev/null)
  NEW=$(printf '%s\n' "$P" | sed -n 's/^PIF_PATCH=//p' | head -n 1)
  from=$(printf '%s\n' "$P" | sed -n 's/^PIF_PATCH_ID=//p' | head -n 1)
  src=$(printf '%s\n' "$P" | sed -n 's/^PIF_PATCH_SRC=//p' | head -n 1)
  is_date "$NEW" || NEW=""
  CHG=""; walk "$CFG"
  keep=""; chg=""; gone=""; odd=""; olds=""
  for _l in $lines; do
    _k=${_l%%=*}; _last=${_l#*=}
    eval "_s=\$S_$_k; _c=\$V_$_k"
    if [ "$_s" != ok ]; then odd="$odd $_k"; keep="$keep $_k=$_last"; continue; fi
    if [ -n "$NEW" ] && [ "$_c" = "$NEW" ]; then keep="$keep $_k=$NEW"; continue; fi     # in step, whoever wrote it
    if [ -n "$_last" ] && [ "$_c" != "$_last" ]; then gone="$gone $_k"; continue; fi    # someone else's date now
    if [ -n "$NEW" ]; then chg="$chg $_k"; olds="$olds $_k=$_c"; fi
    keep="$keep $_k=$_c"
  done
  res=same
  if [ -n "$chg" ]; then
    CHG=$(echo $chg)
    if write_cfg; then
      res=synced
      _nk=""; for _l in $keep; do case " $CHG " in *" ${_l%%=*} "*) _nk="$_nk ${_l%%=*}=$NEW" ;; *) _nk="$_nk $_l" ;; esac; done
      keep=$_nk
      logline "$why: $(echo $olds) -> $NEW from ${from:-?} (${src##*/})"
    else
      res=failed; logline "$why: could not write $(echo $chg) = $NEW"
    fi
  elif [ -z "$NEW" ]; then res=nopif
  fi
  [ -n "$gone" ] && logline "$why: $(echo $gone) changed outside this addon, no longer following PIF"
  write_follow "$(printf '%s\n' $keep)"
  if [ "$res" = same ] || [ "$res" = nopif ]; then
    if [ -n "$gone" ] && [ -z "$keep" ]; then res=elsewhere; elif [ -n "$odd" ]; then res=odd; fi
  fi
  echo "PATCH_RESULT=$res"
  echo "PATCH_DATE=$NEW"
  echo "PATCH_FROM=$from"
  echo "PATCH_KEYS=$(echo $CHG)"
  echo "PATCH_STOPPED=$(echo $gone)"
  [ "$res" != failed ]
}

case "$1" in
  set)
    shift; lock
    out=""; ks=""
    if [ -r "$CFG" ]; then
      CHG=""; walk "$CFG"
      for _k in "$@"; do
        known "$_k" || continue
        case " $ks " in *" $_k "*) continue ;; esac
        eval "_s=\$S_$_k; _c=\$V_$_k"
        [ "$_s" = ok ] && is_date "$_c" || continue
        out="$out $_k=$_c"; ks="$ks $_k"
      done
    fi
    write_follow "$(printf '%s\n' $out)"
    echo "PATCH_FOLLOW=$(echo $ks)" ;;
  sync) lock; sync "$2" ;;
  state)
    ks=""; for _l in $(following); do ks="$ks ${_l%%=*}"; done
    echo "PATCH_FOLLOW=$(echo $ks)"
    for _l in $(following); do echo "PATCH_LAST_${_l%%=*}=${_l#*=}"; done ;;
  watch) printf '%s %s\n' "$(sh "$D/pif_check.sh" 2>/dev/null | sed -n 's/^PIF_PATCH_WATCH=//p' | head -n 1)" "$CFG" ;;
  *) echo "usage: patch_sync.sh set [key...] | sync [why] | state | watch" >&2; exit 2 ;;
esac
exit 0
