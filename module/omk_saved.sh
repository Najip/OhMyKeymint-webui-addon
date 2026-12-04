#!/system/bin/sh
# Saved copy of OhMyKeymint's settings, for after OMK's own folder was wiped.
#
# Uninstalling OMK (the original and its forks alike) deletes /data/misc/keystore/omk: config.toml (OMK's secret seeds
# and device settings), injector.toml (the app list) and the keyboxes. The next OMK then starts from its defaults. This
# keeps one copy of those files per OMK version (the original, and each fork) and offers it back.
#
#   snapshot [force]  refresh the copy of the OMK running now (boot, install, and after every WebUI save). Skipped while
#                     the folder looks wiped (then the copy is what is needed); "force" saves anyway ("Keep current").
#   check             SAVED_STATE=reset|ok|none|na, SAVED_FROM, SAVED_ON, SAVED_PARTS (what a restore would bring back)
#   restore           puts the copy back (backup of the current files first), restarts OMK, Play Store, Play services
#   forget            deletes every saved copy
#
# Wiped or not: a marker file (.omk_control_seen) is left in OMK's folder at every snapshot. OMK's uninstall deletes the
# whole folder, marker included; an update in place (another OMK zip flashed on top) does not. No marker while a copy
# exists means the folder was wiped. OMK only reads the file names it knows, so the marker changes nothing for it.
#
# Restoring the copy of another OMK version (the one in use has none): the app list goes through omk_guard.sh, so the
# original never gets settings it rejects; config.toml only when every setting in it is one the new config.toml also
# has (a setting OMK does not know can stop keymint from starting); keyboxes always.
#
# The copies hold private keys (keyboxes, seeds). They are root-only (700/600) in /data/adb/omk_saved and stay when this
# addon is removed, so nothing is lost when it comes back; "forget" (Health card) deletes them.
ADB="${OMK_TEST_ADB:-/data/adb}"
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
SAVED="$ADB/omk_saved"
BK="$ADB/omk_control/backup"
MARK="$CFGDIR/.omk_control_seen"
FILES="config.toml injector.toml keybox.xml keybox_strongbox.xml"
D="${0%/*}"; [ "$D" = "$0" ] && D=.
[ -f "$D/omk_check.sh" ] || D="$ADB/modules/omk_control"

OMK_INFO=""
omk_info() { [ -n "$OMK_INFO" ] || OMK_INFO=$(sh "$D/omk_check.sh" 2>/dev/null); }
okv() { omk_info; printf '%s\n' "$OMK_INFO" | sed -n "s/^$1=//p" | head -n 1; }
# where the copy of the OMK in use goes: "original", or "fork-<number>" per author and update source
variant() {
  case "$(okv OMK_STATE)" in
    ok) echo original ;;
    fork|unverified) echo "fork-$(printf '%s|%s' "$(okv OMK_AUTHOR)" "$(okv OMK_UPDATE_JSON)" | cksum | cut -d' ' -f1)" ;;
    *) echo "" ;;
  esac
}
vname() { printf '%s %s' "$(okv OMK_AUTHOR)" "$(okv OMK_VERSION)" | sed 's/^ *//; s/ *$//'; }
iget() { sed -n "s/^$2=//p" "$SAVED/$1/info" 2>/dev/null | head -n 1; }
# copies that exist, newest first
copies() { for d in "$SAVED"/*/; do [ -f "$d/info" ] && echo "$(iget "$(basename "$d")" STAMP) $(basename "$d")"; done 2>/dev/null | sort -rn | cut -d' ' -f2; }
any_copy() { [ -n "$(copies | head -n 1)" ]; }
wiped() { [ -d "$CFGDIR" ] && [ ! -e "$MARK" ] && any_copy; }
mark() { : > "$MARK" 2>/dev/null && chmod 600 "$MARK" 2>/dev/null; return 0; }

snapshot() {
  v=$(variant); [ -n "$v" ] || { echo "SAVED_RESULT=na"; return 0; }
  [ -s "$CFGDIR/config.toml" ] && [ -s "$CFGDIR/injector.toml" ] || { echo "SAVED_RESULT=noconfig"; return 0; }
  if [ "$1" != force ] && wiped; then echo "SAVED_RESULT=wiped"; return 0; fi
  # the original OMK's copy only once it accepts its app list (no fork leftovers in it)
  if [ "$v" = original ] && [ -f "$D/omk_guard.sh" ]; then
    case "$(sh "$D/omk_guard.sh" check 2>/dev/null | sed -n 's/^GUARD_STATE=//p')" in fixable) echo "SAVED_RESULT=notclean"; return 0 ;; esac
  fi
  dir="$SAVED/$v"
  mkdir -p "$dir" && chmod 700 "$SAVED" "$dir" || { echo "SAVED_RESULT=failed"; return 1; }
  for f in $FILES; do
    if [ -s "$CFGDIR/$f" ]; then
      cmp -s "$CFGDIR/$f" "$dir/$f" || { cp "$CFGDIR/$f" "$dir/$f.new" && chmod 600 "$dir/$f.new" && mv -f "$dir/$f.new" "$dir/$f"; }
    else rm -f "$dir/$f"; fi
  done
  printf 'NAME=%s\nSAVED=%s\nSTAMP=%s\n' "$(vname)" "$(date '+%Y-%m-%d %H:%M')" "$(date +%s)" > "$dir/info"
  chmod 600 "$dir/info"
  mark
  echo "SAVED_RESULT=ok"
}

# the copy a restore uses: the one of the OMK in use, or else the newest one
pick() { v=$(variant); if [ -n "$v" ] && [ -f "$SAVED/$v/info" ]; then echo "$v"; else copies | head -n 1; fi; }
# every setting in $1 is one $2 also has
same_keys() {
  [ -f "$D/omk_guard.sh" ] || return 1
  sh "$D/omk_guard.sh" keys "$1" | sort -u > "$SAVED/.k1"; sh "$D/omk_guard.sh" keys "$2" | sort -u > "$SAVED/.k2"
  [ -z "$(comm -23 "$SAVED/.k1" "$SAVED/.k2")" ]; r=$?; rm -f "$SAVED/.k1" "$SAVED/.k2"; return $r
}
# what a restore of copy $1 brings back (space separated): app-list settings keybox strongbox
parts() {
  _pp=""; _pc="$SAVED/$1"; _po=0; [ "$1" = "$(variant)" ] && _po=1
  [ -s "$_pc/injector.toml" ] && _pp="$_pp app-list"
  [ -s "$_pc/config.toml" ] && { [ $_po = 1 ] || { [ -s "$CFGDIR/config.toml" ] && same_keys "$_pc/config.toml" "$CFGDIR/config.toml"; }; } && _pp="$_pp settings"
  [ -s "$_pc/keybox.xml" ] && _pp="$_pp keybox"
  [ -s "$_pc/keybox_strongbox.xml" ] && _pp="$_pp strongbox"
  echo "${_pp# }"
}

check() {
  v=$(variant)
  [ -n "$v" ] || { echo "SAVED_STATE=na"; return 0; }
  c=$(pick)
  [ -n "$c" ] || { echo "SAVED_STATE=none"; return 0; }
  if wiped; then echo "SAVED_STATE=reset"; else echo "SAVED_STATE=ok"; fi
  echo "SAVED_FROM=$(iget "$c" NAME)"
  echo "SAVED_ON=$(iget "$c" SAVED)"
  echo "SAVED_OTHER=$([ "$c" = "$v" ] && echo 0 || echo 1)"
  echo "SAVED_PARTS=$(parts "$c")"
}

# put $1 in place of OMK's file $2: owner, mode and SELinux label as OMK needs them (keystore, 1017)
# (shell variables are global: the names here are put's own)
put() {
  _ps="$1"; _pd="$CFGDIR/$2"
  [ -f "$_pd" ] && cp "$_pd" "$BK/$2.$(date -u +%Y-%m-%dT%H-%M-%S-000Z)"
  if [ -f "$_pd" ]; then cat "$_ps" > "$_pd" || return 1
  else
    cp "$_ps" "$_pd.incoming.tmp" && chmod 600 "$_pd.incoming.tmp" && mv -f "$_pd.incoming.tmp" "$_pd" || { rm -f "$_pd.incoming.tmp"; return 1; }
    [ -n "$OMK_TEST_CFG" ] || { chown 1017:1017 "$_pd" 2>/dev/null; restorecon "$_pd" 2>/dev/null; }
  fi
  return 0
}
restore() {
  v=$(variant); [ -n "$v" ] || { echo "SAVED_RESULT=na"; return 1; }
  c=$(pick); [ -n "$c" ] || { echo "SAVED_RESULT=none"; return 1; }
  [ -d "$CFGDIR" ] || { echo "SAVED_RESULT=noconfig"; return 1; }
  src="$SAVED/$c"; p=$(parts "$c"); done_=""
  mkdir -p "$BK" && chmod 700 "$ADB/omk_control" "$BK" 2>/dev/null
  for x in $p; do
    case "$x" in
      app-list)
        f="$src/injector.toml"
        # the original OMK never gets settings it rejects (a fork's copy): they stay in the fork's own saved settings
        if [ "$v" = original ] && [ "$c" != original ] && [ -f "$D/omk_guard.sh" ]; then
          sh "$D/omk_guard.sh" scan "$f" "$SAVED/.inj" >/dev/null; f="$SAVED/.inj"
        fi
        put "$f" injector.toml || { rm -f "$SAVED/.inj"; echo "SAVED_RESULT=failed"; return 1; }
        rm -f "$SAVED/.inj" ;;
      settings)  put "$src/config.toml" config.toml || { echo "SAVED_RESULT=failed"; return 1; } ;;
      keybox)    put "$src/keybox.xml" keybox.xml || { echo "SAVED_RESULT=failed"; return 1; } ;;
      strongbox) put "$src/keybox_strongbox.xml" keybox_strongbox.xml || { echo "SAVED_RESULT=failed"; return 1; } ;;
    esac
    done_="$done_ $x"
  done
  mark
  # OMK reads config.toml and the keyboxes at start: restart all of it, then what caches attestation answers
  mkdir -p "$ADB/omk" 2>/dev/null && touch "$ADB/omk/restart.all" 2>/dev/null
  if [ -z "$OMK_TEST_ADB" ]; then
    am force-stop com.android.vending >/dev/null 2>&1
    killall com.google.android.gms.unstable >/dev/null 2>&1 || pkill -f com.google.android.gms.unstable >/dev/null 2>&1
    am force-stop com.google.android.gms >/dev/null 2>&1
  fi
  echo "SAVED_RESTORED=${done_# }"
  echo "SAVED_RESULT=ok"
}

case "$1" in
  snapshot) snapshot "$2" ;;
  check) check ;;
  restore) restore || exit 1 ;;
  forget) rm -rf "$SAVED"; echo "SAVED_RESULT=ok" ;;
  *) echo "usage: omk_saved.sh snapshot [force]|check|restore|forget"; exit 2 ;;
esac
exit 0
