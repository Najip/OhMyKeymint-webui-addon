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
dlog() { [ -f "$HOME_DIR/debug_log" ] && printf '%s %s: %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$1" "$2" >> "$HOME_DIR/debug.log"; return 0; }

ui_print "- Installing OhMyKeymint-webui-addon (WebUI for OhMyKeymint)"

# Require the original OhMyKeymint (qwq233/OhMyKeymint) before touching anything.
# A copy installed a moment ago, even before the reboot, counts as installed.
OMK_TMP="${TMPDIR:-/data/local/tmp}"
unzip -o "$ZIPFILE" omk_check.sh -d "$OMK_TMP" >&2 || abort "! Failed to read the package"
OMK_INFO=$(sh "$OMK_TMP/omk_check.sh")
omk() { printf '%s\n' "$OMK_INFO" | sed -n "s/^OMK_$1=//p" | head -n 1; }
rm -f "$OMK_TMP/omk_check.sh"

mfr() { printf '%s\n' "$OMK_INFO" | sed -n "s/^MFR_$1=//p" | head -n 1; }

# Same status words and emoji as the WebUI.
case "$(omk STATUS)" in
  active)   ui_print "- ✅ Active: OhMyKeymint $(omk VERSION) is running" ;;
  restart)  ui_print "- 🔄 Needs restart: OhMyKeymint $(omk VERSION) was just installed and starts after the next reboot" ;;
  inactive)
    if [ "$(omk REASON)" = "disabled" ]; then
      ui_print "- 💤 Inactive: OhMyKeymint $(omk VERSION) is installed but disabled in your manager"
    else
      ui_print "- 💤 Inactive: OhMyKeymint $(omk VERSION) is installed but its daemon is not running"
    fi ;;
  error)
    case "$(omk REASON)" in
      noconfig) ui_print "- ⚠️ Error: OhMyKeymint is running but its config.toml cannot be read" ;;
    esac ;;
  *)        ui_print "- 🔍 No OMK found" ;;
esac

# The WebUI is installed anyway. It edits only the original OhMyKeymint, so without it the WebUI stays greyed out
# until it is installed (below, or later from the Main tab).
case "$(omk STATE)" in
  ok) : ;;
  missing)
    ui_print "- The original OhMyKeymint (James Clef, qwq233) is not installed. This WebUI is installed anyway and stays greyed out until it is." ;;
  fork)
    ui_print "- ℹ️ A fork of OhMyKeymint is installed (author: $(omk AUTHOR)). Fine to use: this WebUI is made for the original, so settings only the fork has are not shown. A WebUI the fork brings itself stays on its card." ;;
  *)
    ui_print "- ℹ️ The installed OhMyKeymint has no update link, so it cannot be checked to be the original. It is treated like OMK." ;;
esac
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
  disabled)          ui_print "- ⏸️ RKP-Mfr-Auto-Match $(mfr VERSION) is installed but switched off (switch it on in your module manager to connect them)" ;;
  error)             ui_print "- ⚠️ RKP-Mfr-Auto-Match $(mfr VERSION) is installed but not working ($(mfr ERROR)); see the WebUI's Main tab" ;;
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

# Other keystore injectors (Tricky Store, TEESimulator, ...) conflict with OhMyKeymint when both are on. Nothing is ever
# removed: the other one is only switched off, and you can switch it on again in your module manager.
# TEE_ACT: none | disable (the original is already installed) | replace (download and install it, then disable the other)
TEE_ACT=none
unzip -o "$ZIPFILE" tee_setup.sh -d "$OMK_TMP" >/dev/null 2>&1
if [ -f "$OMK_TMP/tee_setup.sh" ]; then
  TEE_INFO=$(sh "$OMK_TMP/tee_setup.sh" scan 2>/dev/null)
  rm -f "$OMK_TMP/tee_setup.sh"
  TEE_ON=$(printf '%s\n' "$TEE_INFO" | sed -n 's/^TEE_OTHER=[^|]*|\([^|]*\)|\([^|]*\)|1$/\1 \2/p')
  if [ -n "$TEE_ON" ]; then
    ui_print " "
    ui_print "*********************************************************"
    ui_print " Another keystore injector is switched on:"
    printf '%s\n' "$TEE_ON" | while IFS= read -r l; do ui_print "   - $l"; done
    ui_print " Two of them at the same time work against each other."
    [ "$(printf '%s\n' "$TEE_INFO" | sed -n 's/^TEE_TA=//p')" = 1 ] && ui_print " Tricky Addon needs Tricky Store, so it is switched off with it (not removed)."
    if [ "$AUTO" = 1 ]; then
      ui_print " Started from the WebUI: nothing is changed here."
    elif [ "$(omk STATE)" != "missing" ] && [ "$(omk DISABLED)" = 0 ]; then
      # the original or a fork of it: either way OMK is the engine to keep
      ui_print " OhMyKeymint is installed. Switch the other one off?"
      ui_print " (disabled only, not removed)"
      ui_print " "
      ui_print " [+] Volume UP   = switch it off"
      ui_print " [-] Volume DOWN = leave it"
      ui_print " (no key in $KEY_WAIT seconds = leave it)"
      ask_key
      [ "$KEY" = up ] && TEE_ACT=disable
    elif [ "$(omk STATE)" = "missing" ]; then
      ui_print " Replace it with the original OhMyKeymint?"
      ui_print " The latest release is downloaded and installed, then the other is"
      ui_print " switched off (disabled only, not removed). If the download fails,"
      ui_print " nothing is changed."
      ui_print " "
      ui_print " [+] Volume UP   = replace"
      ui_print " [-] Volume DOWN = no"
      ui_print " (no key in $KEY_WAIT seconds = no)"
      ask_key
      [ "$KEY" = up ] && TEE_ACT=replace
    fi
    ui_print " - Keystore injector: $TEE_ACT"
    ui_print "*********************************************************"
    ui_print " "
  elif [ "$(omk STATE)" = "missing" ] && [ "$AUTO" != 1 ]; then
    # No keystore engine installed or switched on at all: offer the original OhMyKeymint. Here the default is to install.
    ui_print " "
    ui_print "*********************************************************"
    ui_print " No keystore engine is installed or switched on"
    ui_print " (OhMyKeymint, Tricky Store, TEESimulator, ...)."
    ui_print " Install the original OhMyKeymint (James Clef, qwq233)?"
    ui_print " The latest release is downloaded and installed right after this"
    ui_print " install finishes. If the download fails, nothing is changed."
    ui_print " "
    ui_print " [-] Volume DOWN = install"
    ui_print " [+] Volume UP   = no"
    ui_print " (no key in $KEY_WAIT seconds = install)"
    TEE_ACT=replace
    ask_key
    [ "$KEY" = up ] && TEE_ACT=none
    case "$TEE_ACT" in replace) ui_print " - OhMyKeymint: install" ;; *) ui_print " - OhMyKeymint: not installed (this WebUI stays greyed out until it is)" ;; esac
    ui_print "*********************************************************"
    ui_print " "
  fi
fi

# Where should this WebUI show up? Nothing on the OhMyKeymint card and no earlier "separate" choice: link right away
# without asking. Otherwise ask (Tricky Addon's WebUI link on that card is left alone unless you say yes, and it is put
# back when the link is switched off or this module is uninstalled).
OMK_W="$ADB/modules/oh_my_keymint/webroot"
LINK_WANT=$(cat "$HOME_DIR/link_omk" 2>/dev/null)
CARD_FREE=0
if [ ! -e "$OMK_W" ] && [ ! -L "$OMK_W" ]; then
  CARD_FREE=1
fi
# OhMyKeymint brings its own WebUI (a real webroot folder with index.html, as some forks do), or an older version of this
# module put it aside: its card keeps it, this WebUI stays on its own card (link.sh never takes it over)
OMK_OWN=0
if { [ -d "$OMK_W" ] && [ ! -L "$OMK_W" ] && [ -f "$OMK_W/index.html" ]; } || \
   { [ "$(cat "$HOME_DIR/link/orig_kind" 2>/dev/null)" = dir ] && [ -f "$HOME_DIR/link/orig_dir/index.html" ]; }; then
  OMK_OWN=1
fi
ui_print " "
ui_print "*********************************************************"
if [ "$TEE_ACT" = replace ] && [ "$LINK_WANT" != 0 ]; then
  # OhMyKeymint is installed right after this: nothing to link to yet, so it is done as soon as it is there
  LINK_ACT=later
  ui_print " WebUI: it becomes the default WebUI on the"
  ui_print " OhMyKeymint card as soon as OhMyKeymint is installed."
  ui_print " OhMyKeymint itself is installed as released (nothing in it"
  ui_print " is modified) and keeps updating from qwq233."
  ui_print " (change it on the Main tab)"
elif [ "$OMK_OWN" = 1 ]; then
  LINK_ACT=own
  ui_print " WebUI: OhMyKeymint brings its own WebUI, so its card"
  ui_print " keeps it. This one stays on this module's own card."
elif [ "$LINK_WANT" = 1 ]; then
  LINK_ACT=link
  ui_print " WebUI: staying linked on the OhMyKeymint card"
  ui_print " (change it on the Main tab)"
elif [ "$CARD_FREE" = 1 ] && [ "$LINK_WANT" != 0 ]; then
  LINK_ACT=link
  ui_print " The OhMyKeymint card has no WebUI,"
  ui_print " so this one is linked there too"
  ui_print " (change it on the Main tab)"
elif [ "$AUTO" = 1 ]; then
  LINK_ACT=separate
  ui_print " WebUI: keeping your earlier choice (separate)"
else
  ui_print " Where should this WebUI show up?"
  ui_print " "
  ui_print " [+] Volume UP   = on the OhMyKeymint card too (linked)"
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
# the "WebUI update available" note (module card, and the update prompt in the RKP WebUI) is old news after any install
rm -f "$HOME_DIR/self_update.note" "$HOME_DIR/update_cache.json"
dlog install "OMK $(omk STATE)/$(omk STATUS), link=$LINK_ACT, engine=$TEE_ACT, auto=$AUTO"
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
  cp -f "$MODPATH/tee_setup.sh" "$LIVE_DIR/tee_setup.sh"
  cp -f "$MODPATH/debuglog.sh" "$LIVE_DIR/debuglog.sh"
  cp -f "$MODPATH/healthcheck.sh" "$LIVE_DIR/healthcheck.sh"
  cp -f "$MODPATH/crosswebui.sh" "$LIVE_DIR/crosswebui.sh"
  cp -f "$MODPATH/diag.sh" "$LIVE_DIR/diag.sh"
  cp -f "$MODPATH/omk_guard.sh" "$LIVE_DIR/omk_guard.sh"
  cp -f "$MODPATH/keepkeys.sh" "$LIVE_DIR/keepkeys.sh"
  cp -f "$MODPATH/filepick.sh" "$LIVE_DIR/filepick.sh"
  cp -f "$MODPATH/strongbox.sh" "$LIVE_DIR/strongbox.sh"
  cp -f "$MODPATH/sbhide_lkm.sh" "$LIVE_DIR/sbhide_lkm.sh"
  cp -f "$MODPATH/sbhide_sys.sh" "$LIVE_DIR/sbhide_sys.sh"
  cp -f "$MODPATH/post-fs-data.sh" "$LIVE_DIR/post-fs-data.sh"
  # The bundled kernel helper objects + loader (check 2 / VINTF). Present only in CI-built zips.
  if [ -d "$MODPATH/lkm" ]; then mkdir -p "$LIVE_DIR/lkm"; cp -rf "$MODPATH/lkm/." "$LIVE_DIR/lkm/" 2>/dev/null; [ -f "$LIVE_DIR/lkm/lkmloader" ] && chmod 0755 "$LIVE_DIR/lkm/lkmloader"; fi
  # The Action button is in the zip only when built with it on; otherwise drop the old copy so the button goes away.
  if [ -f "$MODPATH/action.sh" ]; then cp -f "$MODPATH/action.sh" "$LIVE_DIR/action.sh"; else rm -f "$LIVE_DIR/action.sh"; fi
  # Our own HTTPS downloader (scripts use it for every GitHub download; stock Android has no curl or wget).
  if [ -f "$MODPATH/bin/dl.jar" ]; then mkdir -p "$LIVE_DIR/bin" && cp -f "$MODPATH/bin/dl.jar" "$LIVE_DIR/bin/dl.jar" && chmod 0644 "$LIVE_DIR/bin/dl.jar"; fi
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
  if [ "$LINK_ACT" = link ]; then
    case "$(sh "$LIVE_DIR/link.sh" on 2>/dev/null | sed -n 's/^LINK_RESULT=//p')" in
      ok) ui_print "- Linked: this WebUI is now also on the OhMyKeymint card" ;;
      *)  ui_print "! Could not link the WebUI to the OhMyKeymint card (it stays on this module's card)" ;;
    esac
  elif [ "$LINK_ACT" = later ]; then
    :  # tee_setup.sh links it right after OhMyKeymint is installed
  elif [ "$LINK_ACT" = own ]; then
    # gives OMK's own WebUI back if it was put aside; the earlier wish to link is kept. Nothing chosen yet: link once the
    # card is free (after a switch to the original OMK, which has no WebUI of its own)
    [ -n "$LINK_WANT" ] || { mkdir -p "$HOME_DIR" && : > "$HOME_DIR/link_when_free"; }
    sh "$LIVE_DIR/link.sh" sync >/dev/null 2>&1
  else
    sh "$LIVE_DIR/link.sh" off >/dev/null 2>&1
  fi
fi

# Settings the original OMK rejects in injector.toml (left by a fork): it then routes no app at all. Fixed here too,
# not only at boot; only for the original OMK (a fork's file is never touched), with a backup in Tools > Backups.
if [ -f "$MODPATH/omk_guard.sh" ]; then
  GF=$(sh "$MODPATH/omk_guard.sh" fix 2>/dev/null | sed -n 's/^GUARD_FIXED=//p')
  if [ -n "$GF" ]; then
    ui_print "- Removed settings OhMyKeymint rejects from injector.toml (left by a fork?):"
    ui_print "  $GF"
    ui_print "  OhMyKeymint routes apps again (a backup is in Tools > Backups)."
  fi
fi

# Keep app logins across a keybox change. OMK's default deletes every app key the old keybox certified, and banking
# apps then ask for login again. That one setting is switched off once for each OMK install, the first time this
# addon sees it (keepkeys.sh first: one word on one line, backup first, nothing else in config.toml is touched).
# After that it is the user's own setting (Settings tab) and an update leaves it alone. When OMK is not there yet, or
# is too old to have the setting, the same step runs at every boot and when the WebUI opens, until it could be done.
if [ -f "$MODPATH/keepkeys.sh" ]; then
  KK=$(sh "$MODPATH/keepkeys.sh" first install 2>/dev/null | sed -n 's/^KEEP_RESULT=//p')
  dlog install "keep keys: ${KK:-none}"
  if [ "$KK" = switched ]; then
    ui_print "- Key retirement switched off in OhMyKeymint: changing the keybox"
    ui_print "  no longer signs your apps out. (Settings tab to change it; a backup"
    ui_print "  of config.toml is in Tools > Backups)"
  fi
fi

# The earlier way of hiding StrongBox's keystore2 check used a flag in OMK's own config (the 6666 patched fork's
# "Hide StrongBox support"). That is retired in favour of the separate keystore2 companion (sbhide_ks2). If an older
# build left that flag set, it is taken back here the way its own switch did: the flag in OMK's config goes back to
# false (keepkeys.sh: one word on one line, backup first). The overlay helper module (sbhide_test, Duck checks 1-3)
# is a supported companion now and is LEFT IN PLACE. Nothing else is touched; on a device that never had the flag,
# this is a no-op, so it runs on every build.
if [ -f "$MODPATH/keepkeys.sh" ]; then
  SBR=$(KK_KEY=mask_strongbox_feature KK_FLAG=sbclean_pending sh "$MODPATH/keepkeys.sh" apply install 2>/dev/null | sed -n 's/^KEEP_RESULT=//p')
  dlog install "patched-omk hide strongbox flag taken back: option=${SBR:-none}"
  if [ "$SBR" = switched ]; then
    ui_print "- The earlier patched-OMK Hide StrongBox toggle was switched off; the companion handles it now."
    ui_print "  Reboot once to finish."
  fi
fi

# Apply the keystore injector choice
if [ "$HOT_OK" = "1" ] && [ -f "$LIVE_DIR/tee_setup.sh" ]; then
  case "$TEE_ACT" in
    disable)
      sh "$LIVE_DIR/tee_setup.sh" disable >/dev/null 2>&1
      ui_print "- The other keystore injector is switched off (not removed). It takes effect after a reboot" ;;
    replace)
      # Installing another module from inside this install would collide with the manager, so it runs right after this one is done.
      ui_print "- OhMyKeymint will be downloaded and installed right after this install finishes."
      ui_print "  Then the other injector is switched off and you reboot. Progress: Main tab"
      if [ "$MODPATH" = "$LIVE_DIR" ]; then
        ( sleep 25; sh "$LIVE_DIR/tee_setup.sh" replace > "$HOME_DIR/tee_setup.result" 2>&1; sh "$LIVE_DIR/status.sh" ) >/dev/null 2>&1 &
      fi ;;
  esac
fi

# (Re)start the new-app monitor so the fresh version runs without a reboot.
[ "$HOT_OK" = "1" ] && [ -f "$LIVE_DIR/autotarget.sh" ] && sh "$LIVE_DIR/autotarget.sh" restart >/dev/null 2>&1

# Remember the Play Integrity provider state if nothing was remembered since this boot.
[ "$HOT_OK" = "1" ] && [ -f "$LIVE_DIR/pif_check.sh" ] && sh "$LIVE_DIR/pif_check.sh" snapshot ifnew >/dev/null 2>&1

# Show the status in the module manager right away.
[ "$HOT_OK" = "1" ] && sh "$LIVE_DIR/status.sh"

# Tell the WebUI updater how this install ended: hot (live now) or reboot (the manager finishes it at the next boot).
printf '%s\n' "$([ "$HOT_OK" = "1" ] && echo hot || echo reboot)" > "$HOME_DIR/install_state" 2>/dev/null

if [ "$HOT_OK" = "1" ]; then
  ui_print "- Hot-install complete (WebUI ready immediately, no reboot required)"
  ui_print "- If the manager still shows the old version or WebUI: close and reopen the manager,"
  ui_print "  then pull down on the Modules page to refresh it"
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
    if [ "$TEE_ACT" = replace ]; then
      sh "$LIVE_DIR/tee_setup.sh" replace > "$HOME_DIR/tee_setup.result" 2>&1
      sh "$LIVE_DIR/status.sh"
    fi
  ) >/dev/null 2>&1 &
fi
