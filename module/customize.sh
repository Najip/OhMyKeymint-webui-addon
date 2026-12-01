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

# Require the original Oh My Keymint (qwq233/OhMyKeymint) before touching anything.
# A copy installed a moment ago, even before the reboot, counts as installed.
OMK_TMP="${TMPDIR:-/data/local/tmp}"
unzip -o "$ZIPFILE" omk_check.sh -d "$OMK_TMP" >&2 || abort "! Failed to read the package"
OMK_INFO=$(sh "$OMK_TMP/omk_check.sh")
omk() { printf '%s\n' "$OMK_INFO" | sed -n "s/^OMK_$1=//p" | head -n 1; }
rm -f "$OMK_TMP/omk_check.sh"

case "$(omk STATE)" in
  ok)
    ui_print "- Oh My Keymint $(omk VERSION) found"
    if [ "$(omk SOURCE)" = "pending" ]; then
      ui_print "- It was just installed and starts after the next reboot; the WebUI is ready now and can save once OMK has created its config"
    fi
    [ "$(omk DISABLED)" = "1" ] && ui_print "! The Oh My Keymint module is disabled in your manager"
    ;;
  fork)
    ui_print "*********************************************************"
    ui_print "! A fork of Oh My Keymint is installed (author: $(omk AUTHOR))"
    ui_print "! Only the original is supported:"
    ui_print "! https://github.com/qwq233/OhMyKeymint"
    abort    "*********************************************************"
    ;;
  unverified)
    ui_print "*********************************************************"
    ui_print "! Could not verify the installed Oh My Keymint is the original"
    ui_print "! (its module.prop has no update link). Install the release from"
    ui_print "! https://github.com/qwq233/OhMyKeymint"
    abort    "*********************************************************"
    ;;
  *)
    ui_print "*********************************************************"
    ui_print "! Oh My Keymint is not installed"
    ui_print "! Install it first, then flash this module:"
    ui_print "! https://github.com/qwq233/OhMyKeymint"
    abort    "*********************************************************"
    ;;
esac

# Extract everything ourselves so the order is the same on every manager.
unzip -o "$ZIPFILE" -x 'META-INF/*' -d "$MODPATH" >&2 || abort "! Failed to extract module files"
[ -f "$MODPATH/webroot/index.html" ] || abort "! webroot missing from the package"
touch "$MODPATH/skip_mount"

if [ "$(omk CONFIG)" != "1" ]; then
  ui_print "- OMK has not created its config folder yet; it appears after OMK's first start"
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
  cp -f "$MODPATH/omk_check.sh" "$LIVE_DIR/omk_check.sh"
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
