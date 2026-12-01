#!/system/bin/sh
# Puts this WebUI on the Oh My Keymint module card (as well as our own card), or takes it off again.
# Usage: sh link.sh status | on | off | sync | ta-remove | ta-keep
#
# How: the manager opens "<module>/webroot" for the card of that module. OMK has no WebUI of its own;
# the one people usually see there is Tricky Addon's (module id TA_utl), which links its folder into
# /data/adb/modules/oh_my_keymint/webroot at boot, only when nothing is there yet.
# "on" puts a link to our webroot there instead. Whatever was there before is remembered and put back by "off"
# (a link is recreated while its target exists, a real folder is moved back), so uninstalling this module
# always leaves OMK's card as it was by default.
# OMK's own files are never touched. Only the webroot entry in its module folder changes.
ADB="${OMK_TEST_ADB:-/data/adb}"
MODS="$ADB/modules"
OMK="$MODS/oh_my_keymint"
TA="$MODS/TA_utl"
OURS="$MODS/omk_control/webroot"
HOME_DIR="$ADB/omk_control"
ST="$HOME_DIR/link"
FLAG="$HOME_DIR/link_omk"
W="$OMK/webroot"

# none | ours | tricky | link | dir | other
kind() {
  if [ -L "$W" ]; then
    t=$(readlink "$W")
    case "$t" in
      "$OURS"|"$OURS"/) echo ours ;;
      "$TA"/*) echo tricky ;;
      *) echo link ;;
    esac
  elif [ -d "$W" ]; then echo dir
  elif [ -e "$W" ]; then echo other
  else echo none
  fi
}

prop() { sed -n "s/^$2=//p" "$1/module.prop" 2>/dev/null | head -n 1; }

on() {
  [ -d "$OMK" ] || { echo "LINK_RESULT=noomk"; return 1; }
  [ -f "$OURS/index.html" ] || { echo "LINK_RESULT=noweb"; return 1; }
  k=$(kind)
  [ "$k" = other ] && { echo "LINK_RESULT=blocked"; return 1; }
  mkdir -p "$ST" && chmod 700 "$HOME_DIR" "$ST"
  case "$k" in
    ours) ;;
    none)
      echo none > "$ST/orig_kind"
      ln -s "$OURS" "$W" || { echo "LINK_RESULT=failed"; return 1; } ;;
    tricky|link)
      readlink "$W" > "$ST/orig_target"
      echo link > "$ST/orig_kind"
      rm -f "$W"
      ln -s "$OURS" "$W" || { echo "LINK_RESULT=failed"; return 1; } ;;
    dir)
      rm -rf "$ST/orig_dir"
      mv "$W" "$ST/orig_dir" || { echo "LINK_RESULT=failed"; return 1; }
      echo dir > "$ST/orig_kind"
      ln -s "$OURS" "$W" || { mv "$ST/orig_dir" "$W"; echo "LINK_RESULT=failed"; return 1; } ;;
  esac
  echo 1 > "$FLAG"
  echo "LINK_RESULT=ok"
}

off() {
  if [ -d "$HOME_DIR" ]; then echo 0 > "$FLAG"; fi
  if [ "$(kind)" = ours ]; then
    rm -f "$W"
    case "$(cat "$ST/orig_kind" 2>/dev/null)" in
      dir)  [ -d "$ST/orig_dir" ] && [ ! -e "$W" ] && mv "$ST/orig_dir" "$W" ;;
      link) t=$(cat "$ST/orig_target" 2>/dev/null)
            [ -n "$t" ] && [ -e "$t" ] && [ ! -e "$W" ] && ln -s "$t" "$W" ;;
    esac
  fi
  rm -rf "$ST"
  echo "LINK_RESULT=ok"
}

# At boot: if the link is wanted but something else is on the card now (OMK or Tricky Addon was updated), put ours back.
sync() {
  [ "$(cat "$FLAG" 2>/dev/null)" = 1 ] || return 0
  [ -d "$OMK" ] || return 0
  [ "$(kind)" = ours ] || on
}

status() {
  if [ -d "$OMK" ]; then echo "LINK_OMK=present"; else echo "LINK_OMK=absent"; fi
  k=$(kind)
  echo "LINK_KIND=$k"
  if [ "$k" = ours ] || [ "$k" = tricky ] || [ "$k" = link ]; then echo "LINK_TARGET=$(readlink "$W")"; fi
  if [ "$(cat "$FLAG" 2>/dev/null)" = 1 ]; then echo "LINK_WANT=1"; else echo "LINK_WANT=0"; fi
  echo "LINK_ORIG=$(cat "$ST/orig_kind" 2>/dev/null || echo none)"
  if [ -d "$TA" ]; then
    if [ -f "$TA/remove" ]; then s=removing; elif [ -f "$TA/disable" ]; then s=disabled; else s=installed; fi
    echo "TA_STATE=$s"
    echo "TA_VERSION=$(prop "$TA" version)"
    echo "TA_NAME=$(prop "$TA" name)"
  else
    echo "TA_STATE=absent"
  fi
}

case "$1" in
  on)        on ;;
  off)       off ;;
  sync)      sync ;;
  ta-remove) [ -d "$TA" ] && touch "$TA/remove" && echo "LINK_RESULT=ok" || echo "LINK_RESULT=absent" ;;
  ta-keep)   rm -f "$TA/remove"; echo "LINK_RESULT=ok" ;;
  *)         status ;;
esac
exit 0
