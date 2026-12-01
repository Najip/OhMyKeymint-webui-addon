#!/system/bin/sh
# OhMyKeymint-webui-addon installer, hot install.
# The module has no native libraries, boot scripts or mounts, so the WebUI is
# usable right after flashing and an update never needs a reboot.
# Pattern follows RKP-Mfr-Auto-Match: swap files into the live module directory,
# stamp module.prop last, then clear the manager's pending-update marker.
SKIPUNZIP=1

ADB="${OMK_TEST_ADB:-/data/adb}"
LIVE_DIR="$ADB/modules/omk_control"
HOME_DIR="$ADB/omk_control"

ui_print "- Installing OhMyKeymint-webui-addon (WebUI for Oh My Keymint)"

# Extract everything ourselves so the order is the same on every manager.
unzip -o "$ZIPFILE" -x 'META-INF/*' -d "$MODPATH" >&2 || abort "! Failed to extract module files"
[ -f "$MODPATH/webroot/index.html" ] || abort "! webroot missing from the package"
touch "$MODPATH/skip_mount"

if [ ! -d /data/misc/keystore/omk ] && [ -z "$OMK_TEST_ADB" ]; then
  ui_print "! OMK config folder not found yet."
  ui_print "! Install Oh My Keymint and reboot once, then open this WebUI."
fi

mkdir -p "$HOME_DIR/backup"
chmod 700 "$HOME_DIR" "$HOME_DIR/backup"

HOT_OK=0
if [ "$MODPATH" = "$LIVE_DIR" ]; then
  # Manager installed in place, nothing to copy.
  HOT_OK=1
else
  mkdir -p "$LIVE_DIR"
  [ -f "$MODPATH/uninstall.sh" ] && cp -f "$MODPATH/uninstall.sh" "$LIVE_DIR/uninstall.sh"
  touch "$LIVE_DIR/skip_mount"

  # Swap the WebUI through a staging directory. If staging or the final rename
  # fails, the previous WebUI stays in place instead of being deleted first.
  WEB_NEW="$LIVE_DIR/webroot.new.$$"
  WEB_OLD="$LIVE_DIR/webroot.old.$$"
  rm -rf "$WEB_NEW" "$WEB_OLD"
  if cp -af "$MODPATH/webroot" "$WEB_NEW" 2>/dev/null && [ -f "$WEB_NEW/index.html" ]; then
    [ -d "$LIVE_DIR/webroot" ] && mv "$LIVE_DIR/webroot" "$WEB_OLD" 2>/dev/null
    if mv "$WEB_NEW" "$LIVE_DIR/webroot" 2>/dev/null; then
      rm -rf "$WEB_OLD"
      HOT_OK=1
    else
      [ -d "$WEB_OLD" ] && mv "$WEB_OLD" "$LIVE_DIR/webroot" 2>/dev/null
      rm -rf "$WEB_NEW" "$WEB_OLD"
      ui_print "! WebUI swap failed, keeping the previous WebUI"
    fi
  else
    rm -rf "$WEB_NEW"
    ui_print "! Could not stage the new WebUI, keeping the previous WebUI"
  fi

  # module.prop last: the version shown in the manager flips only after the
  # WebUI has landed.
  [ "$HOT_OK" = "1" ] && cp -f "$MODPATH/module.prop" "$LIVE_DIR/module.prop"
fi

if [ "$HOT_OK" = "1" ] && [ "$MODPATH" != "$LIVE_DIR" ]; then
  # Clear the manager's pending update marker right after it finishes installing.
  (
    sleep 1
    rm -f "$LIVE_DIR/update"
    rm -rf "$MODPATH"
    sleep 1
    rm -f "$LIVE_DIR/update"
  ) >/dev/null 2>&1 &
fi

if [ "$HOT_OK" = "1" ]; then
  ui_print "- Hot-install complete (WebUI ready immediately, no reboot required)"
else
  ui_print "- Reboot required for the manager to finish the install"
fi
