#!/system/bin/sh
# Runs when the module is removed. Cleans up everything this module created.
# OMK's own files (config.toml, injector.toml, keybox.xml, keybox_strongbox.xml) are never touched.
ADB="${OMK_TEST_ADB:-/data/adb}"
CFG="${OMK_TEST_CFG:-/data/misc/keystore/omk}"

# Give the OhMyKeymint card back its own WebUI setting (what was there before, or nothing) before our files go away.
case "$0" in */*) SELF="${0%/*}" ;; *) SELF="." ;; esac
[ -f "$SELF/link.sh" ] && sh "$SELF/link.sh" off >/dev/null 2>&1

# A fork running again: its settings removed for the original OMK go back now (only when saved from that same fork).
# Settings still owed then stay in /data/adb/omk_fork_settings, for this addon to offer when it is installed again.
[ -f "$SELF/omk_guard.sh" ] && sh "$SELF/omk_guard.sh" uninstall >/dev/null 2>&1

# Stop the new-app monitor first (its pid file lives in the folder removed below).
P=$(cat "$ADB/omk_control/autotarget.pid" 2>/dev/null)
if [ -n "$P" ] && tr '\0' ' ' < "/proc/$P/cmdline" 2>/dev/null | grep -q autotarget; then kill "$P" 2>/dev/null; fi

# Backups of config and keyboxes (they can hold private keys) and the keybox library.
# Not /data/adb/omk_saved (the saved copy of OMK's settings) nor /data/adb/omk_fork_settings: they are kept on purpose,
# for when OMK is reinstalled; the Health card's Forget deletes them (see omk_saved.sh).
rm -rf "$ADB/omk_control"

# Temp files left behind by an interrupted write (only the names this module uses).
rm -f "$CFG/keybox.xml.incoming.tmp" "$CFG/keybox_strongbox.xml.incoming.tmp" \
      "$CFG/config.toml.new" "$CFG/injector.toml.new"

# Staging folders left behind by an interrupted hot install.
rm -rf "$ADB/modules/omk_control"/webroot.new.* "$ADB/modules/omk_control"/webroot.old.* "$ADB/modules/omk_control"/webui.old.*
exit 0
