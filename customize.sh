#!/system/bin/sh
# OMK Control installer - hot install (no reboot needed).
# The module ships no system files, so nothing has to be mounted at boot.
SKIPUNZIP=1

ui_print "- OMK Control: WebUI for Oh My Keymint"

# Extract module files ourselves so we control the order.
unzip -o "$ZIPFILE" -x 'META-INF/*' -d "$MODPATH" >&2 || abort "! Failed to extract module files"

# Nothing to mount: tell the manager to skip the mount step.
touch "$MODPATH/skip_mount"

# Hot install: place a live copy so the WebUI is usable right away.
# (The manager still moves its own copy into place on the next boot; both are identical.)
LIVE="/data/adb/modules/$MODID"
mkdir -p "$LIVE" && cp -af "$MODPATH"/. "$LIVE"/ \
  && ui_print "- Installed live: open the WebUI now, no reboot needed" \
  || ui_print "! Live copy failed; the WebUI will be available after a reboot"

if [ ! -d /data/misc/keystore/omk ]; then
  ui_print "! OMK config folder not found yet."
  ui_print "! Install Oh My Keymint and reboot once, then open this WebUI."
fi

mkdir -p /data/adb/omk_control/backup
chmod 700 /data/adb/omk_control /data/adb/omk_control/backup

ui_print "- Open the WebUI from the module list in KernelSU / WebUI X"
ui_print "- Setting changes apply via restart buttons; only a few need a reboot"
