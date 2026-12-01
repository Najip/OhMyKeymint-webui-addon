#!/system/bin/sh
# Detects the original Oh My Keymint (qwq233/OhMyKeymint) and prints KEY=VALUE lines.
# Used by customize.sh (refuse to install) and by the WebUI (status card).
#
# OMK_STATE:  ok          original OMK found
#             missing     not installed (or scheduled for removal)
#             fork        a module with OMK's id but a different author/update source
#             unverified  OMK-like module whose module.prop has no update source to verify
# OMK_SOURCE: live        installed and active
#             pending     freshly installed/updated, waiting for a reboot (still counts as installed)
#
# Official identity (template/module.prop upstream): id oh_my_keymint, author "James Clef",
# updateJson under raw.githubusercontent.com/qwq233/OhMyKeymint/. A fork keeps the id but
# changes author and updateJson. Note: this reads module.prop only, it cannot see binaries.

ADB="${OMK_TEST_ADB:-/data/adb}"
ID="oh_my_keymint"
OFFICIAL_PREFIX="https://raw.githubusercontent.com/qwq233/ohmykeymint/"
LIVE="$ADB/modules/$ID"
PEND="$ADB/modules_update/$ID"

prop() { sed -n "s/^$1=//p" "$2" 2>/dev/null | head -n 1 | tr -d '\r'; }

file=""; source=""; removed=0
[ -f "$LIVE/remove" ] && removed=1
if [ -f "$PEND/module.prop" ]; then
  file="$PEND/module.prop"; source="pending"
elif [ -f "$LIVE/module.prop" ] && [ "$removed" = "0" ]; then
  file="$LIVE/module.prop"; source="live"
fi

state="missing"; author=""; version=""; uj=""
if [ -n "$file" ]; then
  author=$(prop author "$file")
  version=$(prop version "$file")
  uj=$(prop updateJson "$file")
  lc=$(printf '%s' "$uj" | tr 'A-Z' 'a-z')
  case "$lc" in "$OFFICIAL_PREFIX"*) uj_ok=1 ;; *) uj_ok=0 ;; esac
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
pid=$(cat "$ADB/omk/keymint-daemon.pid" 2>/dev/null)
[ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && running=1

config=0
[ -d "${OMK_TEST_CFG:-/data/misc/keystore/omk}" ] && config=1

echo "OMK_STATE=$state"
echo "OMK_SOURCE=$source"
echo "OMK_VERSION=$version"
echo "OMK_AUTHOR=$author"
echo "OMK_UPDATE_JSON=$uj"
echo "OMK_DISABLED=$disabled"
echo "OMK_RUNNING=$running"
echo "OMK_CONFIG=$config"
exit 0
