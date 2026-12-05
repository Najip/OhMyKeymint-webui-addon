#!/system/bin/sh
# Keeps app logins across a keybox change.
#
# By default Oh My Keymint deletes every app key that the previous keybox certified as soon as the keybox changes
# ([main] retire_stale_keybox_bound_keys = true in its config.toml, OMK 1.2.5 and newer). Banking apps and other apps
# with fingerprint login then find their key gone and ask for login or registration again. This script switches that
# one setting off, at every install or update of this addon:
#
#   arm      customize.sh: do it (again) for this install. A small flag stays until it could be done.
#   apply    switch it off now when OMK's config.toml has it switched on. Prints KEEP_RESULT=
#              switched  it was on and is off now (a backup of config.toml went to Tools > Backups first)
#              off       already off, nothing written
#              absent    this config has no such setting (OMK older than 1.2.5), nothing written
#              noconfig  OMK has not made its config.toml yet, nothing written
#              odd       the setting is there in a form this script does not know, nothing written
#              failed    it could not be written; the file is as it was
#   boot     service.sh: "apply" while the flag is there (OMK was not installed, or too old, at install time)
#   state    KEEP_STATE=on|off|absent|noconfig|odd
#
# This is the only change this module ever makes to config.toml outside the WebUI's own Save, and it is as small as
# it can be: on that one line the word true becomes false, and only when the line is already there (OMK writes it
# itself). Nothing is added, no other line is touched, the secret seeds are copied as they are and never shown.
# Switching it off deletes nothing. Once done, the user's own choice stands: switched back on in the Main tab, it
# stays on until the next install or update of this addon.
ADB="${OMK_TEST_ADB:-/data/adb}"
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
CFG="$CFGDIR/config.toml"
HOME_DIR="$ADB/omk_control"
BK="$HOME_DIR/backup"
FLAG="$HOME_DIR/${KK_FLAG:-keepkeys_pending}"
TMP="${OMK_TEST_TMP:-$HOME_DIR}/.keepkeys.tmp"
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
  tail -n 20 "$HOME_DIR/guard.log" > "$HOME_DIR/guard.log.tmp" 2>/dev/null && mv -f "$HOME_DIR/guard.log.tmp" "$HOME_DIR/guard.log"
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
  ( umask 077; : > "$TMP" ) 2>/dev/null
  walk "$CFG" "$TMP"
  # the copy must be the same file with that one word changed, or nothing is written
  walk "$TMP"
  if [ "$KK_STATE" != off ] || [ ! -s "$TMP" ] ||
     [ "$(grep -v "$KEY" "$CFG" 2>/dev/null)" != "$(grep -v "$KEY" "$TMP" 2>/dev/null)" ] ||
     [ "$(grep -c "$KEY" "$CFG" 2>/dev/null)" != "$(grep -c "$KEY" "$TMP" 2>/dev/null)" ]; then
    rm -f "$TMP"; echo "KEEP_RESULT=failed"; return 1
  fi
  # the backup is named like the WebUI's, so it shows in Tools > Backups and can be restored there
  _bk="$BK/config.toml.$(date -u +%Y-%m-%dT%H-%M-%S-000Z)"
  cp "$CFG" "$_bk" 2>/dev/null && [ -s "$_bk" ] || { rm -f "$TMP" "$_bk"; echo "KEEP_RESULT=failed"; return 1; }
  chmod 600 "$_bk" 2>/dev/null
  # Into the existing file, so its owner, mode and SELinux label stay as OMK needs them, and written over the old
  # text without emptying the file first ("1<>" opens it as it is; the new text is longer, so nothing old is left
  # behind). The file therefore holds a complete config at every moment: an OMK that starts right then never finds
  # an empty one, which it would take for a first start and fill with new secrets.
  cat "$TMP" 1<> "$CFG" 2>/dev/null
  walk "$CFG"
  if [ "$KK_STATE" != off ] || [ "$(cat "$CFG" 2>/dev/null)" != "$(cat "$TMP" 2>/dev/null)" ]; then
    cat "$_bk" > "$CFG" 2>/dev/null     # put the file back exactly as it was
    rm -f "$TMP"; echo "KEEP_RESULT=failed"; return 1
  fi
  rm -f "$TMP" "$FLAG"
  logline "switched $KEY off in config.toml (${1:-apply})"
  echo "KEEP_RESULT=switched"
}

case "$1" in
  arm) mkdir -p "$HOME_DIR" 2>/dev/null && : > "$FLAG"; echo "KEEP_ARMED=$([ -f "$FLAG" ] && echo yes || echo no)" ;;
  apply) apply "$2" ;;
  boot) if [ -f "$FLAG" ]; then apply boot; else echo "KEEP_RESULT=notarmed"; fi ;;
  state) echo "KEEP_STATE=$(state)" ;;
  *) echo "usage: keepkeys.sh arm|apply|boot|state"; exit 2 ;;
esac
exit 0
