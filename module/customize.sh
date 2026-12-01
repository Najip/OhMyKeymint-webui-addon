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

# Play Integrity provider (PIF Inject by KOWX712, Play Integrity Fork by osm0sis, ...): information only, never blocks the install.
# Several can be installed; the one that is switched on is the one that counts.
unzip -o "$ZIPFILE" pif_check.sh -d "$OMK_TMP" >&2 2>/dev/null
if [ -f "$OMK_TMP/pif_check.sh" ]; then
  PIF_INFO=$(sh "$OMK_TMP/pif_check.sh" 2>/dev/null)
  rm -f "$OMK_TMP/pif_check.sh"
  pif() { printf '%s\n' "$PIF_INFO" | sed -n "s/^PIF_$1=//p" | head -n 1; }
  PIF_ON=$(printf '%s\n' "$PIF_INFO" | sed -n 's/^PIF_MOD=\([^|]*\)|\([^|]*\)|\([^|]*\)|[^|]*|1|.*/\2 \3/p' | head -n 1)
  PIF_N=$(printf '%s\n' "$PIF_INFO" | grep -c '^PIF_MOD=')
  if [ "$PIF_N" = "0" ]; then
    ui_print "- 🟡 No Play Integrity provider found. For device integrity install PIF Inject (KOWX712) or Play Integrity Fork (osm0sis)"
  elif [ -n "$(pif CONFLICT)" ]; then
    ui_print "- ⚠️ More than one Play Integrity provider is switched on ($(pif CONFLICT)); keep only one"
  elif [ -n "$PIF_ON" ]; then
    case "$(pif STATUS)" in
      restart) ui_print "- 🔄 Play Integrity provider: $PIF_ON (restart needed)" ;;
      *)       ui_print "- ✅ Play Integrity provider: $PIF_ON" ;;
    esac
  else
    ui_print "- 💤 Play Integrity provider installed but switched off ($PIF_N found)"
  fi
  case "$(printf '%s\n' "$PIF_INFO" | sed -n 's/^ZYGISK_STATE=//p')" in
    found) : ;;
    *) ui_print "- 🟡 Zygisk not detected; Play Integrity providers need it" ;;
  esac
fi

# Recommended pair (information only, never blocks the install).
case "$(mfr STATE)" in
  installed|pending) ui_print "- 🟢 RKP-Mfr-Auto-Match $(mfr VERSION) is installed (recommended)" ;;
  *)                 ui_print "- 🟡 Recommended: RKP-Mfr-Auto-Match is not installed: https://github.com/Najip/RKP-Mfr-Auto-Match/releases/latest" ;;
esac

# Choices (volume keys; no key press takes the default)
KEY_WAIT=10
# Started from the WebUI update button: nobody is at the volume keys, so keep what was chosen before and ask nothing.
AUTO=0
[ -f "$HOME_DIR/auto_update" ] && AUTO=1
# Waits for one volume key press and sets KEY to up, down or none (nothing pressed, or no way to read keys).
# The countdown only starts after the question is on screen, and it is printed so you can see it running.
ask_key() {
  KEY=none
  if [ -n "${OMK_TEST_KEYFILE-}" ]; then   # tests: one answer per line, one line per question
    k=$(head -n 1 "$OMK_TEST_KEYFILE" 2>/dev/null); sed -i 1d "$OMK_TEST_KEYFILE" 2>/dev/null
    KEY="${k:-none}"; return
  fi
  command -v getevent >/dev/null 2>&1 || return
  KEYF="$OMK_TMP/omk_key.$$"; : > "$KEYF"
  getevent -ql > "$KEYF" 2>/dev/null &
  GEP=$!
  ui_print " "
  ui_print " [*] You have $KEY_WAIT seconds, starting now"
  sleep 1
  ev=""; i=$KEY_WAIT
  while [ "$i" -gt 0 ]; do
    ev=$(grep -m1 -E 'KEY_VOLUME(UP|DOWN) +DOWN' "$KEYF" 2>/dev/null)
    [ -n "$ev" ] && break
    [ $((i % 2)) = 0 ] && ui_print "     $i ..."
    sleep 1; i=$((i - 1))
  done
  kill "$GEP" 2>/dev/null; wait "$GEP" 2>/dev/null; rm -f "$KEYF"
  case "$ev" in
    *VOLUMEUP*)   KEY=up ;;
    *VOLUMEDOWN*) KEY=down ;;
  esac
}

TA_DIR="$ADB/modules/TA_utl"
TA_ACT=keep
[ -d "$TA_DIR" ] && [ -f "$TA_DIR/remove" ] && TA_ACT=remove   # already on its way out
if [ -d "$TA_DIR" ] && [ ! -f "$TA_DIR/remove" ] && [ "$AUTO" = 0 ]; then
  ui_print " "
  ui_print "*********************************************************"
  ui_print " Tricky Addon (Update Target List) is installed."
  ui_print " It can put its own WebUI on the Oh My Keymint card,"
  ui_print " which gets in the way of this one."
  ui_print " Remove it? It is removed at the next reboot."
  ui_print " "
  ui_print " [+] Volume UP   = No, keep it"
  ui_print " [-] Volume DOWN = Yes, remove it"
  ui_print " (no key in $KEY_WAIT seconds = Yes)"
  ask_key
  case "$KEY" in
    up) TA_ACT=keep;   ui_print " "; ui_print " - Keeping Tricky Addon" ;;
    *)  TA_ACT=remove; ui_print " "; ui_print " - Tricky Addon will be removed at the next reboot" ;;
  esac
fi

# Where should this WebUI show up? Nothing else on the Oh My Keymint card (or only Tricky Addon's, which is going away),
# and no earlier "separate" choice: link right away without asking. Otherwise ask.
OMK_W="$ADB/modules/oh_my_keymint/webroot"
LINK_WANT=$(cat "$HOME_DIR/link_omk" 2>/dev/null)
CARD_FREE=0
if [ ! -e "$OMK_W" ] && [ ! -L "$OMK_W" ]; then
  CARD_FREE=1
elif [ "$TA_ACT" = remove ] && [ -L "$OMK_W" ]; then
  case "$(readlink "$OMK_W")" in "$TA_DIR"/*) CARD_FREE=1 ;; esac
fi
ui_print " "
ui_print "*********************************************************"
if [ "$LINK_WANT" = 1 ]; then
  LINK_ACT=link
  ui_print " WebUI: staying linked on the Oh My Keymint card"
  ui_print " (change it on the Main tab)"
elif [ "$CARD_FREE" = 1 ] && [ "$LINK_WANT" != 0 ]; then
  LINK_ACT=link
  ui_print " The Oh My Keymint card has no WebUI,"
  ui_print " so this one is linked there too"
  ui_print " (change it on the Main tab)"
elif [ "$AUTO" = 1 ]; then
  LINK_ACT=separate
  ui_print " WebUI: keeping your earlier choice (separate)"
else
  ui_print " Where should this WebUI show up?"
  ui_print " "
  ui_print " [+] Volume UP   = on the Oh My Keymint card too (linked)"
  ui_print "                   and on this module's own card"
  ui_print " [-] Volume DOWN = only on this module's own card (separate)"
  ui_print " (no key in $KEY_WAIT seconds = separate)"
  LINK_ACT=separate
  ask_key
  case "$KEY" in
    up) LINK_ACT=link ;;
  esac
  ui_print " "
  ui_print " - WebUI: $LINK_ACT (you can change this later on the Main tab)"
fi
ui_print "*********************************************************"
ui_print " "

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
  cp -f "$MODPATH/pif_check.sh" "$LIVE_DIR/pif_check.sh"
  cp -f "$MODPATH/link.sh" "$LIVE_DIR/link.sh"
  cp -f "$MODPATH/selfupdate.sh" "$LIVE_DIR/selfupdate.sh"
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

# Apply the choices
if [ "$HOT_OK" = "1" ] && [ -f "$LIVE_DIR/link.sh" ]; then
  [ "$TA_ACT" = remove ] && sh "$LIVE_DIR/link.sh" ta-remove >/dev/null 2>&1
  if [ "$LINK_ACT" = link ]; then
    case "$(sh "$LIVE_DIR/link.sh" on 2>/dev/null | sed -n 's/^LINK_RESULT=//p')" in
      ok) ui_print "- Linked: this WebUI is now also on the Oh My Keymint card" ;;
      *)  ui_print "! Could not link the WebUI to the Oh My Keymint card (it stays on this module's card)" ;;
    esac
  else
    sh "$LIVE_DIR/link.sh" off >/dev/null 2>&1
  fi
fi

# (Re)start the new-app monitor so the fresh version runs without a reboot.
[ "$HOT_OK" = "1" ] && [ -f "$LIVE_DIR/autotarget.sh" ] && sh "$LIVE_DIR/autotarget.sh" restart >/dev/null 2>&1

# Remember the Play Integrity provider state if nothing was remembered since this boot.
[ "$HOT_OK" = "1" ] && [ -f "$LIVE_DIR/pif_check.sh" ] && sh "$LIVE_DIR/pif_check.sh" snapshot ifnew >/dev/null 2>&1

# Show the status in the module manager right away.
[ "$HOT_OK" = "1" ] && sh "$LIVE_DIR/status.sh"

if [ "$HOT_OK" = "1" ]; then
  ui_print "- Hot-install complete (WebUI ready immediately, no reboot required)"
else
  ui_print "- Reboot required for the manager to finish the install"
fi

if [ "$HOT_OK" = "1" ] && [ "$MODPATH" != "$LIVE_DIR" ]; then
  # Clear the manager's pending update marker once it has finished installing. The manager still reads the extracted
  # files after this script ends (and creates the marker when it is done), so wait for that marker before removing
  # anything; removing $MODPATH too early makes the manager fail with "No such file or directory".
  (
    n=0
    while [ ! -f "$LIVE_DIR/update" ] && [ "$n" -lt 60 ]; do sleep 1; n=$((n + 1)); done
    sleep 2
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
