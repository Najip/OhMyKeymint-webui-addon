#!/system/bin/sh
# Keeps app logins across a keybox change.
#
# By default Oh My Keymint deletes every app key that the previous keybox certified as soon as the keybox changes
# ([main] retire_stale_keybox_bound_keys = true in its config.toml, OMK 1.2.5 and newer). Banking apps and other apps
# with fingerprint login then find their key gone and ask for login or registration again. This script switches that
# one setting off ONCE for each Oh My Keymint install, the first time it sees one. After that the setting is the
# user's: it has its own folded card at the end of the Settings tab, and nothing here changes it again.
#
#   first    install, every boot, and the WebUI when it opens: the first fix. Prints KEEP_RESULT=
#              kept      the first fix was already done for this OMK install: nothing is read further or written,
#                        whatever the setting says now is the user's choice
#              switched  it was on and is off now (a backup of config.toml went to Tools > Backups first)
#              off       already off, nothing written
#              absent    this config has no such setting (OMK older than 1.2.5), nothing written; asked again later
#              noconfig  OMK has not made its config.toml yet, nothing written; asked again later
#              odd       the setting is there in a form this script does not know, nothing written
#              failed    it could not be written; the file is as it was
#   mine     the WebUI, after the user changed the setting there: from now on it is the user's choice for this OMK
#            install, also when the first fix never got to run
#   apply    switch it off now when it is on, whatever was done before (same results, without "kept")
#   boot     the same as "first" (the name older boot scripts call)
#   arm      older installers: leaves a flag, nothing reads it any more
#   state    KEEP_STATE=on|off|absent|noconfig|odd, then KEEP_FIRST=done|pending
#
# "This OMK install" is told by a short fingerprint of the root seed OMK generates when it first writes its config
# (fp below). A config with another seed is another install (OMK put on a phone for the first time, or wiped and
# installed again): the first fix runs for it once more. Kept in keepkeys_done: the fingerprint and who set the
# setting last (addon or user). Never the seed itself.
#
# This is the only change this module ever makes to config.toml outside the WebUI's own writes, and it is as small
# as it can be: on that one line the word true becomes false, and only when the line is already there (OMK writes it
# itself). Nothing is added, no other line is touched, the secret seeds are copied as they are and never shown.
# Switching it off deletes nothing.
ADB="${OMK_TEST_ADB:-/data/adb}"
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
CFG="$CFGDIR/config.toml"
HOME_DIR="$ADB/omk_control"
BK="$HOME_DIR/backup"
FLAG="$HOME_DIR/${KK_FLAG:-keepkeys_pending}"
DONE="$HOME_DIR/keepkeys_done"
TMP="${OMK_TEST_TMP:-$HOME_DIR}/.keepkeys.$$.tmp"
# KK_KEY: the same switch for one other true/false setting of [main] (customize.sh uses it to take back the option of a
# feature that went out by mistake); KK_FLAG keeps that apart from this script's own flag.
KEY=${KK_KEY:-retire_stale_keybox_bound_keys}
CR=$(printf '\r')

# walk FILE [OUT]: reads FILE line by line with shell built-ins only (no program is started per line).
# Sets KK_STATE to on|off|absent|odd for the setting inside the [main] table. With OUT it also writes the file there,
# every line as it is (blanks, comments, line ends), except that a switched-on setting line gets "false".
walk() {
  _in_main=0; _hits=0; KK_STATE=absent
  [ -n "$2" ] && : > "$2"
  while IFS= read -r _l || [ -n "$_l" ]; do
    _out=$_l
    _t=${_l%"$CR"}                       # a Windows line end is not part of the text
    _t=${_t#"${_t%%[! 	]*}"}             # without the blanks in front
    case "$_t" in
      "["*)                               # a table header: only exactly [main] counts
        _h=${_t%%#*}; _h=${_h%"${_h##*[! 	]}"}
        if [ "$_h" = "[main]" ]; then _in_main=1; else _in_main=0; fi ;;
      "$KEY"*)
        if [ "$_in_main" = 1 ]; then
          _k=${_t%%=*}; _k=${_k%"${_k##*[! 	]}"}
          case "$_t" in *=*) ;; *) _k="" ;; esac
          if [ "$_k" = "$KEY" ]; then
            _hits=$((_hits + 1))
            _post=${_l#*=}                              # after the "=", as in the file
            _v=${_post#"${_post%%[! 	]*}"}             # the value, with whatever follows it
            _lead=${_post%"$_v"}
            _vv=${_v%"$CR"}; _vv=${_vv%%#*}; _vv=${_vv%"${_vv##*[! 	]}"}   # the value alone
            case "$_vv" in
              true)  KK_STATE=on;  _out="${_l%%=*}=${_lead}false${_v#true}" ;;
              false) KK_STATE=off ;;
              *)     KK_STATE=odd ;;
            esac
          fi
        fi ;;
    esac
    [ -n "$2" ] && printf '%s\n' "$_out" >> "$2"
  done < "$1"
  [ "$_hits" -gt 1 ] && KK_STATE=odd      # twice in one table is not valid TOML: leave such a file alone
  return 0
}

state() { [ -r "$CFG" ] || { echo noconfig; return 0; }; walk "$CFG"; echo "$KK_STATE"; }

logline() {
  mkdir -p "$HOME_DIR" 2>/dev/null
  echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$HOME_DIR/guard.log"
  tail -n 20 "$HOME_DIR/guard.log" > "$HOME_DIR/guard.log.$$.tmp" 2>/dev/null && mv -f "$HOME_DIR/guard.log.$$.tmp" "$HOME_DIR/guard.log" || rm -f "$HOME_DIR/guard.log.$$.tmp"
}

apply() {
  [ -r "$CFG" ] || { echo "KEEP_RESULT=noconfig"; return 0; }
  walk "$CFG"
  case "$KK_STATE" in
    on) ;;
    off) rm -f "$FLAG"; echo "KEEP_RESULT=off"; return 0 ;;
    *) echo "KEEP_RESULT=$KK_STATE"; return 0 ;;
  esac
  mkdir -p "${TMP%/*}" "$BK" 2>/dev/null; chmod 700 "$HOME_DIR" "$BK" 2>/dev/null
  # the copy holds OMK's secrets for a moment: readable by root only, in a folder only root can enter
  trap 'rm -f "$TMP" "$TMP.a" "$TMP.b"; exit 130' INT TERM HUP
  ( umask 077; : > "$TMP" ) 2>/dev/null
  walk "$CFG" "$TMP"
  # the copy must be the same file with that one word changed, or nothing is written
  walk "$TMP"
  _ca="$TMP.a"; _cb="$TMP.b"
  ( umask 077; grep -v -- "$KEY" "$CFG" > "$_ca" 2>/dev/null; grep -v -- "$KEY" "$TMP" > "$_cb" 2>/dev/null )
  _same=0; cmp -s "$_ca" "$_cb" && _same=1
  rm -f "$_ca" "$_cb"
  if [ "$KK_STATE" != off ] || [ ! -s "$TMP" ] || [ "$_same" != 1 ] ||
     [ "$(grep -c -- "$KEY" "$CFG" 2>/dev/null)" != "$(grep -c -- "$KEY" "$TMP" 2>/dev/null)" ]; then
    rm -f "$TMP"; trap - INT TERM HUP; echo "KEEP_RESULT=failed"; return 1
  fi
  # the backup is named like the WebUI's, so it shows in Tools > Backups and can be restored there
  _bk="$BK/config.toml.$(date -u +%Y-%m-%dT%H-%M-%S-000Z)"
  cp "$CFG" "$_bk" 2>/dev/null && [ -s "$_bk" ] || { rm -f "$TMP" "$_bk"; trap - INT TERM HUP; echo "KEEP_RESULT=failed"; return 1; }
  chmod 600 "$_bk" 2>/dev/null
  # Into the existing file, so its owner, mode and SELinux label stay as OMK needs them, and written over the old
  # text without emptying the file first ("1<>" opens it as it is; the new text is longer, so nothing old is left
  # behind). The file therefore holds a complete config at every moment: an OMK that starts right then never finds
  # an empty one, which it would take for a first start and fill with new secrets.
  cat "$TMP" 1<> "$CFG" 2>/dev/null
  walk "$CFG"
  if [ "$KK_STATE" != off ] || ! cmp -s "$CFG" "$TMP"; then
    cat "$_bk" > "$CFG" 2>/dev/null     # put the file back exactly as it was
    rm -f "$TMP"; trap - INT TERM HUP; echo "KEEP_RESULT=failed"; return 1
  fi
  rm -f "$TMP" "$FLAG"
  trap - INT TERM HUP
  logline "switched $KEY off in config.toml (${1:-apply})"
  echo "KEEP_RESULT=switched"
}

# fp: a short fingerprint of this OMK install. OMK generates [crypto] root_kek_seed once, when it first writes its
# config, so another seed means another install. The seed line goes straight from the file into the hash program:
# it is never put in a variable, on a command line or in a file. Only 16 characters of the hash are kept.
#   none    this config has no such line (yet)      nohash  no hash program here: every config counts as the same
hash_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum 2>/dev/null && return 0; fi
  for _b in /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/magisk/busybox; do
    [ -x "$_b" ] && "$_b" sha256sum 2>/dev/null && return 0
  done
  md5sum 2>/dev/null
}
fp() {
  _h=$(sed -n '/^[[:space:]]*\[crypto\]/,/^[[:space:]]*\[/{/^[[:space:]]*root_kek_seed[[:space:]]*=/p;}' "$CFG" 2>/dev/null |
       hash_stdin | cut -c1-16)
  case "$_h" in
    "") echo nohash ;;
    e3b0c44298fc1c14|d41d8cd98f00b204) echo none ;;     # the hash of nothing at all
    *) echo "$_h" ;;
  esac
}
done_for_this() { [ -f "$DONE" ] && [ "$(sed -n 's/^fp=//p' "$DONE" 2>/dev/null | head -n 1)" = "$(fp)" ]; }
mark() {  # addon|user
  mkdir -p "$HOME_DIR" 2>/dev/null
  { echo "fp=$(fp)"; echo "by=$1"; } > "$DONE.$$.tmp" 2>/dev/null && mv -f "$DONE.$$.tmp" "$DONE" 2>/dev/null || rm -f "$DONE.$$.tmp"
}

first() {
  [ -r "$CFG" ] || { echo "KEEP_RESULT=noconfig"; return 0; }
  if done_for_this; then rm -f "$FLAG"; echo "KEEP_RESULT=kept"; return 0; fi
  _r=$(apply "$1" | sed -n 's/^KEEP_RESULT=//p' | head -n 1)
  case "$_r" in
    switched|off) mark addon; rm -f "$FLAG" ;;
  esac
  echo "KEEP_RESULT=${_r:-failed}"
}

case "$1" in
  first) first "${2:-first}" ;;
  boot) first boot ;;
  mine) if [ -r "$CFG" ]; then mark user; fi; echo "KEEP_MINE=$(done_for_this && echo yes || echo no)" ;;
  arm) mkdir -p "$HOME_DIR" 2>/dev/null && : > "$FLAG"; echo "KEEP_ARMED=$([ -f "$FLAG" ] && echo yes || echo no)" ;;
  apply) apply "$2" ;;
  state) _s=$(state); echo "KEEP_STATE=$_s"
         if [ "$_s" != noconfig ] && done_for_this; then echo "KEEP_FIRST=done"; else echo "KEEP_FIRST=pending"; fi ;;
  *) echo "usage: keepkeys.sh first|mine|apply|boot|state"; exit 2 ;;
esac
exit 0
