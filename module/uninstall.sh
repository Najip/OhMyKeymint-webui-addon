#!/system/bin/sh
# Runs when the module is removed. Cleans up everything this module created.
# OMK's own files (config.toml, injector.toml, keybox.xml, keybox_strongbox.xml) are never touched.
ADB="${OMK_TEST_ADB:-/data/adb}"
CFG="${OMK_TEST_CFG:-/data/misc/keystore/omk}"

# Give the OhMyKeymint card back its own WebUI setting (what was there before, or nothing) before our files go away.
case "$0" in */*) SELF="${0%/*}" ;; *) SELF="." ;; esac
[ -f "$SELF/link.sh" ] && sh "$SELF/link.sh" off >/dev/null 2>&1

# Hide StrongBox is run from this module: without it nothing could switch the hide off again, so take it back here
# (its overlay module is marked for removal, our own flag in OMK's config goes back to false; nothing else in
# config.toml is touched). Only when it is in use.
if [ -f "$SELF/strongbox.sh" ]; then
  SBQ=$(sh "$SELF/strongbox.sh" quick 2>/dev/null)
  case "$SBQ" in *OVERLAY=yes*|*MASK=on*) sh "$SELF/strongbox.sh" disable >/dev/null 2>&1 ;; esac
fi

# Stop the new-app monitor first (its pid file lives in the folder removed below).
P=$(cat "$ADB/omk_control/autotarget.pid" 2>/dev/null)
if [ -n "$P" ] && tr '\0' ' ' < "/proc/$P/cmdline" 2>/dev/null | grep -q autotarget; then kill "$P" 2>/dev/null; fi

# Backups of config and keyboxes (they can hold private keys) and the keybox library.
rm -rf "$ADB/omk_control"

# Temp files left behind by an interrupted write (only the names this module uses).
rm -f "$CFG/keybox.xml.incoming.tmp" "$CFG/keybox_strongbox.xml.incoming.tmp" \
      "$CFG/config.toml.new" "$CFG/injector.toml.new"

# Staging folders left behind by an interrupted hot install.
rm -rf "$ADB/modules/omk_control"/webroot.new.* "$ADB/modules/omk_control"/webroot.old.* "$ADB/modules/omk_control"/webui.old.*
exit 0
