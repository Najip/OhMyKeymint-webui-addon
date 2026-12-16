#!/system/bin/sh
# Runs when the module is removed. Cleans up everything this module created.
# OMK's own files (config.toml, injector.toml, keybox.xml, keybox_strongbox.xml) are never touched.
ADB="${OMK_TEST_ADB:-/data/adb}"
CFG="${OMK_TEST_CFG:-/data/misc/keystore/omk}"

# Give the OhMyKeymint card back its own WebUI setting (what was there before, or nothing) before our files go away.
case "$0" in */*) SELF="${0%/*}" ;; *) SELF="." ;; esac
[ -f "$SELF/link.sh" ] && sh "$SELF/link.sh" off >/dev/null 2>&1
# Hot-swapped Play Integrity providers: none may stay paused once we are gone (pif_pick.sh release).
[ -f "$SELF/pif_pick.sh" ] && sh "$SELF/pif_pick.sh" release >/dev/null 2>&1

# Stop the new-app monitor first (its pid file lives in the folder removed below).
P=$(cat "$ADB/omk_control/autotarget.pid" 2>/dev/null)
case "$P" in
  ''|0|*[!0-9]*) ;;
  *)
    if tr '\0' ' ' < "/proc/$P/cmdline" 2>/dev/null | grep -q autotarget; then
      kill "$P" 2>/dev/null
      _w=0
      while [ "$_w" -lt 10 ] && kill -0 "$P" 2>/dev/null; do
        sleep 0.1 2>/dev/null || { sleep 1; break; }
        _w=$((_w + 1))
      done
    fi ;;
esac

# Backups of config and keyboxes (they can hold private keys) and the keybox library.
rm -rf "$ADB/omk_control"

# Temp files left behind by an interrupted write (only the names this module uses).
rm -f "$CFG/keybox.xml.incoming.tmp" "$CFG"/keybox.xml.incoming.*.tmp \
      "$CFG/keybox_strongbox.xml.incoming.tmp" "$CFG"/keybox_strongbox.xml.incoming.*.tmp \
      "$CFG/config.toml.incoming.tmp" "$CFG"/config.toml.incoming.*.tmp \
      "$CFG/injector.toml.incoming.tmp" "$CFG"/injector.toml.incoming.*.tmp \
      "$CFG/config.toml.new" "$CFG"/config.toml.*.new \
      "$CFG/injector.toml.new" "$CFG"/injector.toml.*.new

# Staging folders left behind by an interrupted hot install.
rm -rf "$ADB/modules/omk_control"/webroot.new.* "$ADB/modules/omk_control"/webroot.old.* "$ADB/modules/omk_control"/webui.old.*
exit 0
