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

mfr() { printf '%s\n' "$OMK_INFO" | sed -n "s/^MFR_$1=//p" | head -n 1; }

# Same status words and emoji as the WebUI.
case "$(omk STATUS)" in
  active)   ui_print "- ✅ Active: Oh My Keymint $(omk VERSION) is running" ;;
  restart)  ui_print "- 🔄 Needs restart: Oh My Keymint $(omk VERSION) was just installed and starts after the next reboot" ;;
  inactive)
    if [ "$(omk REASON)" = "disabled" ]; then
      ui_print "- 💤 Inactive: Oh My Keymint $(omk VERSION) is installed but disabled in your manager"
    else
      ui_print "- 💤 Inactive: Oh My Keymint $(omk VERSION) is installed but its daemon is not running"
    fi ;;
  error)
    case "$(omk REASON)" in
      noconfig) ui_print "- ⚠️ Error: Oh My Keymint is running but its config.toml cannot be read" ;;
      fork)       ui_print "- ⚠️ Error: a fork of Oh My Keymint is installed (author: $(omk AUTHOR)); only the original by qwq233 (James Clef) is supported" ;;
      unverified) ui_print "- ⚠️ Error: could not verify the installed Oh My Keymint is the original (no update link in its module.prop)" ;;
    esac ;;
  *)        ui_print "- 🔍 No OMK found" ;;
esac

# Only the original is accepted; nothing is touched otherwise.
if [ "$(omk STATE)" != "ok" ]; then
  ui_print "*********************************************************"
  ui_print "! Install the original Oh My Keymint (qwq233 / James Clef) first, then flash this module:"
  ui_print "! https://github.com/qwq233/OhMyKeymint/releases/latest"
  abort    "*********************************************************"
fi
[ "$(omk STATUS)" = "restart" ] && ui_print "- The WebUI is ready now and can save once OMK has created its config"

# Recommended pair (information only, never blocks the install).
case "$(mfr STATE)" in
  installed|pending) ui_print "- 🟢 RKP-Mfr-Auto-Match $(mfr VERSION) is installed (recommended)" ;;
  *)                 ui_print "- 🟡 Recommended: RKP-Mfr-Auto-Match is not installed: https://github.com/Najip/RKP-Mfr-Auto-Match/releases/latest" ;;
esac

# Extract everything ourselves so the order is the same on every manager.
unzip -o "$ZIPFILE" -x 'META-INF/*' -d "$MODPATH" >&2 || abort "! Failed to extract module files"
[ -f "$MODPATH/webroot/index.html" ] || abort "! webroot missing from the package"
touch "$MODPATH/skip_mount"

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
  cp -f "$MODPATH/status.sh" "$LIVE_DIR/status.sh"
  cp -f "$MODPATH/service.sh" "$LIVE_DIR/service.sh"
  cp -f "$MODPATH/autotarget.sh" "$LIVE_DIR/autotarget.sh"
  cp -f "$MODPATH/exclude.list" "$LIVE_DIR/exclude.list"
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
    # The manager may rewrite module.prop once the installer is done; put the status line back.
    sleep 3
    sh "$LIVE_DIR/status.sh"
    sleep 12
    sh "$LIVE_DIR/status.sh"
  ) >/dev/null 2>&1 &
fi

# (Re)start the new-app monitor so the fresh version runs without a reboot.
[ "$HOT_OK" = "1" ] && [ -f "$LIVE_DIR/autotarget.sh" ] && sh "$LIVE_DIR/autotarget.sh" restart >/dev/null 2>&1

# Show the status in the module manager right away.
[ "$HOT_OK" = "1" ] && sh "$LIVE_DIR/status.sh"

if [ "$HOT_OK" = "1" ]; then
  ui_print "- Hot-install complete (WebUI ready immediately, no reboot required)"
else
  ui_print "- Reboot required for the manager to finish the install"
fi
