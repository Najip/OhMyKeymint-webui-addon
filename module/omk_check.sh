#!/system/bin/sh
# Detects the original OhMyKeymint (qwq233/OhMyKeymint) and prints KEY=VALUE lines.
# Used by customize.sh (refuse to install) and by the WebUI (status card).
#
# OMK_STATE:  ok          original OMK found
#             missing     not installed (or scheduled for removal)
#             fork        a module with OMK's id but a different author/update source
#             unverified  OMK-like module whose module.prop has no update source to verify
# OMK_SOURCE: live        installed and active
#             pending     freshly installed/updated, waiting for a reboot (still counts as installed)
# OMK_STATUS: what to show the user
#             active      OMK is running                                   (emoji check mark)
#             restart     just installed, starts after the next reboot     (emoji arrows)
#             inactive    installed and genuine, but not running           (emoji zzz): stopped or disabled
#             missing     no OMK found                                     (emoji magnifier)
#             error       something is wrong                               (emoji warning): OMK runs but
#                         config.toml cannot be read
#             A fork (or an OMK that cannot be verified) gets the same status words as the original: it is a
#             variant of OMK, not an error. OMK_STATE says which one it is.
# OMK_REASON: noconfig | disabled | stopped | "" (details for inactive / error)
# MFR_STATE:  installed | disabled | pending | missing   RKP-Mfr-Auto-Match (recommended pair), module.prop id rkp_mfr_auto
#             | error   installed: switched on and working (shown as Connected); disabled: switched off in the module
#             manager (its disable flag), so it does not run; error: switched on but not working, see MFR_ERROR
# MFR_ERROR:  fork (not Najip's module: another update source) | files (its boot script is missing) |
#             notrun (it did not run at this boot: no boot marker of it, and its last.log is older than the boot)
#             | zygisk (it ran, but no Zygisk)
#
# Official identity (template/module.prop upstream): id oh_my_keymint, author "James Clef",
# updateJson under raw.githubusercontent.com/qwq233/OhMyKeymint/. A fork keeps the id but
# changes author and updateJson. Note: this reads module.prop only, it cannot see binaries.
# The daily Canary build of qwq233's code (Najip/OhMyKeymint, release "Canary") is the original too: unmodified code,
# only its version ("-Canary") and updateJson (that release) differ.

ADB="${OMK_TEST_ADB:-/data/adb}"
ID="oh_my_keymint"
OFFICIAL_PREFIX="https://raw.githubusercontent.com/qwq233/ohmykeymint/"
CANARY_PREFIX="https://github.com/najip/ohmykeymint/releases/download/canary/"
LIVE="$ADB/modules/$ID"
PEND="$ADB/modules_update/$ID"

# Read one key from a module.prop into $PV with shell built-ins only: no sed/head/tr, and no $(...) subshell either
# (this runs while the WebUI opens, before its first screen; in Android's own shell printf is a program too).
_CR=$(printf '\r')
propv() { PV=""; { while IFS= read -r _l || [ -n "$_l" ]; do case "$_l" in "$1="*) _l=${_l#*=}; PV=${_l%"$_CR"}; return 0 ;; esac; done < "$2"; } 2>/dev/null; return 0; }
# The first line of a file into $L1, the same way (empty when there is none).
line1() { L1=""; { IFS= read -r L1 || :; } 2>/dev/null < "$1"; return 0; }

file=""; source=""; removed=0
[ -f "$LIVE/remove" ] && removed=1
if [ -f "$PEND/module.prop" ]; then
  file="$PEND/module.prop"; source="pending"
elif [ -f "$LIVE/module.prop" ] && [ "$removed" = "0" ]; then
  file="$LIVE/module.prop"; source="live"
fi

state="missing"; author=""; version=""; vcode=""; uj=""
if [ -n "$file" ]; then
  propv author "$file"; author=$PV
  propv version "$file"; version=$PV
  propv versionCode "$file"; vcode=$PV
  propv updateJson "$file"; uj=$PV
  # compared in lower case; the spellings qwq233 uses need no tr process
  case "$uj" in
    https://raw.githubusercontent.com/qwq233/OhMyKeymint/*|"$OFFICIAL_PREFIX"*) uj_ok=1 ;;
    https://github.com/Najip/OhMyKeymint/releases/download/Canary/*|"$CANARY_PREFIX"*) uj_ok=1 ;;
    *) lc=$(printf '%s' "$uj" | tr 'A-Z' 'a-z')
       case "$lc" in "$OFFICIAL_PREFIX"*|"$CANARY_PREFIX"*) uj_ok=1 ;; *) uj_ok=0 ;; esac ;;
  esac
  case "$author" in "James Clef"|"qwq233") au_ok=1 ;; *) au_ok=0 ;; esac
  if [ "$uj_ok" = "1" ] && [ "$au_ok" = "1" ]; then
    state="ok"
  elif [ -z "$uj" ] && [ "$au_ok" = "1" ]; then
    state="unverified"
  else
    state="fork"
  fi
fi

disabled=0
[ -f "$LIVE/disable" ] && disabled=1

running=0
line1 "$ADB/omk/keymint-daemon.pid"; pid=$L1
case "$pid" in ''|0|*[!0-9]*) ;; *) kill -0 "$pid" 2>/dev/null && running=1 ;; esac

CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
config=0
[ -d "$CFGDIR" ] && config=1
cfgfile=0
[ -r "$CFGDIR/config.toml" ] && cfgfile=1

status="missing"; reason=""
case "$state" in
  missing) status="missing" ;;
  ok|fork|unverified)
    if [ "$source" = "pending" ]; then status="restart"
    elif [ "$disabled" = "1" ]; then status="inactive"; reason="disabled"
    elif [ "$running" = "0" ]; then status="inactive"; reason="stopped"
    elif [ "$cfgfile" = "0" ]; then status="error"; reason="noconfig"
    else status="active"; fi ;;
esac

# Recommended pair: RKP-Mfr-Auto-Match
MFR_ID="rkp_mfr_auto"
MFR_LIVE="$ADB/modules/$MFR_ID"
MFR_PEND="$ADB/modules_update/$MFR_ID"
mfr="missing"; mfr_version=""; mfr_code=""; mfr_uj=""
mfr_file=""
if [ -f "$MFR_PEND/module.prop" ]; then mfr="pending"; mfr_file="$MFR_PEND/module.prop"
elif [ -f "$MFR_LIVE/module.prop" ] && [ ! -f "$MFR_LIVE/remove" ]; then
  mfr="installed"; mfr_file="$MFR_LIVE/module.prop"
  [ -f "$MFR_LIVE/disable" ] && mfr="disabled"
fi
if [ -n "$mfr_file" ]; then
  propv version "$mfr_file"; mfr_version=$PV; propv versionCode "$mfr_file"; mfr_code=$PV; propv updateJson "$mfr_file"; mfr_uj=$PV
fi
# Switched on: is it really working? Its boot script rewrites last.log at every boot (also when it has nothing to do).
mfr_err=""
if [ "$mfr" = installed ]; then
  case "$mfr_uj" in
    https://raw.githubusercontent.com/Najip/RKP-Mfr-Auto-Match/*|https://raw.githubusercontent.com/najip/rkp-mfr-auto-match/*) ;;
    *) case "$(printf '%s' "$mfr_uj" | tr 'A-Z' 'a-z')" in
         https://raw.githubusercontent.com/najip/rkp-mfr-auto-match/*) ;;
         *) mfr_err=fork ;;
       esac ;;
  esac
  if [ -z "$mfr_err" ] && [ ! -f "$MFR_LIVE/post-fs-data.sh" ]; then mfr_err=files; fi
  if [ -z "$mfr_err" ]; then
    # Did it run at this boot? Its boot script leaves a small marker in memory (/dev, gone after every reboot; since
    # RKP v0.4.0): that is proof. Without the marker, the time of last.log is compared with the boot time, but that
    # alone raised false alarms: the script runs so early that on many phones the clock is not set yet, so the file
    # carries an old time although it was written at this boot. A time from before 2020 is such an unset clock: then
    # nothing can be said, and nothing is reported.
    # (the times are only read when there is no marker: that is the usual case on every boot since RKP v0.4.0)
    ran=0
    if [ -e "${OMK_TEST_RKP_MARK:-/dev/.rkp_mfr_auto_boot_dbg}" ]; then ran=1
    else
      btime="${OMK_TEST_BTIME:-$(sed -n 's/^btime //p' /proc/stat 2>/dev/null)}"
      lt=$(stat -c %Y "$MFR_LIVE/last.log" 2>/dev/null)
      if [ -n "$lt" ] && { [ -z "$btime" ] || [ "$lt" -ge "$btime" ] || [ "$lt" -lt 1577836800 ]; }; then ran=1; fi
    fi
    if [ "$ran" = 0 ]; then mfr_err=notrun
    else line1 "$MFR_LIVE/last.log"; case "$L1" in "Zygisk backend missing"*) mfr_err=zygisk ;; esac; fi
  fi
  [ -n "$mfr_err" ] && mfr="error"
fi

echo "OMK_STATE=$state"
echo "OMK_SOURCE=$source"
echo "OMK_VERSION=$version"
echo "OMK_VERSION_CODE=$vcode"
echo "OMK_AUTHOR=$author"
echo "OMK_UPDATE_JSON=$uj"
echo "OMK_DISABLED=$disabled"
echo "OMK_RUNNING=$running"
echo "OMK_CONFIG=$config"
echo "OMK_STATUS=$status"
echo "OMK_REASON=$reason"
echo "MFR_STATE=$mfr"
echo "MFR_VERSION=$mfr_version"
echo "MFR_VERSION_CODE=$mfr_code"
echo "MFR_UPDATE_JSON=$mfr_uj"
echo "MFR_ERROR=$mfr_err"
exit 0
