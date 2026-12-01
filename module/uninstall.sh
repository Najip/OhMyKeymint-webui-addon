#!/system/bin/sh
# Runs when the module is removed. Cleans up everything this module created.
# OMK's own files (config.toml, injector.toml, keybox.xml, keybox_strongbox.xml) are never touched.
ADB="${OMK_TEST_ADB:-/data/adb}"
CFG="${OMK_TEST_CFG:-/data/misc/keystore/omk}"

# Backups of config and keyboxes (they can hold private keys) and the keybox library.
rm -rf "$ADB/omk_control"

# Temp files left behind by an interrupted write (only the names this module uses).
rm -f "$CFG/keybox.xml.incoming.tmp" "$CFG/keybox_strongbox.xml.incoming.tmp" \
      "$CFG/config.toml.new" "$CFG/injector.toml.new"

# Staging folders left behind by an interrupted hot install.
rm -rf "$ADB/modules/omk_control"/webroot.new.* "$ADB/modules/omk_control"/webroot.old.*
exit 0
