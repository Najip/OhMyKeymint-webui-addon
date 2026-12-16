#!/system/bin/sh
# Makes this WebUI the default WebUI of the OhMyKeymint module card, or puts it back on this module's own card.
# Usage: sh link.sh status | on | off | sync | desc <text>
#
# How: the manager opens "<module>/webroot" for the card of that module. OMK has no WebUI of its own;
# the one people usually see there is Tricky Addon's (module id TA_utl), which links its folder into
# /data/adb/modules/oh_my_keymint/webroot at boot, only when nothing is there yet.
# "on" puts a link to our WebUI there instead. Whatever was there before is remembered and put back by "off"
# (a link is recreated while its target exists, a real folder is moved back), so uninstalling this module
# always leaves OMK's card as it was by default.
# While linked, this module's own card has no WebUI (no Open button): our files are kept in "webui" instead of
# "webroot" (the manager only shows Open for a module that has a webroot), the same way Tricky Addon does it.
# "off" (and "sync" when OMK is gone) moves them back so the WebUI is never left unreachable.
# While it is linked, the description line of OMK's card in the manager also carries our status ("desc"), like our own card does.
# The original description is saved and put back by "off" (and so when this module is uninstalled).
# Tricky Addon coming back: it is noticed when it goes from absent to present (installed again, or a pending install). If this
# WebUI was linked at that moment, the link is switched off again so this module's own card has its WebUI (Open button) back
# and the OMK card is Tricky Addon's again. The WebUI has a button to replace Tricky Addon's WebUI with this one afterwards,
# which never removes Tricky Addon.
# OMK's own files are never touched. Only the webroot entry and the description line in its module folder change.
# A WebUI that the OMK module ships itself (a real webroot folder with an index.html, as some forks have, e.g. the
# ITxiao6666 variant; the original has none) is never taken over: "on" refuses (LINK_RESULT=ownweb), and a WebUI that
# was taken over before is given back ("sync", at boot or when our WebUI opens). The wish to link is kept, so after a
# switch to the original OMK our WebUI goes on its card again.
ADB="${OMK_TEST_ADB:-/data/adb}"
MODS="$ADB/modules"
OMK="$MODS/oh_my_keymint"
TA="$MODS/TA_utl"
OURS_DIR="$MODS/omk_control"
WEBUI="$OURS_DIR/webui"
WEBROOT="$OURS_DIR/webroot"
HOME_DIR="$ADB/omk_control"
dlog() {
  [ -f "$HOME_DIR/debug_log" ] || return 0
  printf '%s %s: %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$1" "$2" >> "$HOME_DIR/debug.log"
  _sz=$(wc -c < "$HOME_DIR/debug.log" 2>/dev/null | tr -d ' ')
  case "$_sz" in ''|*[!0-9]*) return 0 ;; esac
  [ "$_sz" -gt 200000 ] && { tail -n 1500 "$HOME_DIR/debug.log" > "$HOME_DIR/debug.log.$$.tmp" && mv -f "$HOME_DIR/debug.log.$$.tmp" "$HOME_DIR/debug.log" || rm -f "$HOME_DIR/debug.log.$$.tmp"; }
  return 0
}
ST="$HOME_DIR/link"
FLAG="$HOME_DIR/link_omk"
W="$OMK/webroot"
OMK_PROP="$OMK/module.prop"

TA_SEEN="$HOME_DIR/ta_seen"

# The first line of a file into $L1 with shell built-ins only (empty when there is none): "status" runs while the WebUI
# opens, and each $(cat ...) was a subshell plus a process.
line1() { L1=""; { IFS= read -r L1 || :; } 2>/dev/null < "$1"; return 0; }
want_link() { line1 "$FLAG"; [ "$L1" = 1 ]; }

# Tricky Addon is there (installed, or installed and waiting for a reboot), and not on its way out.
ta_present() {
  { [ -d "$TA" ] && [ ! -f "$TA/remove" ]; } || { [ -f "$ADB/modules_update/TA_utl/module.prop" ] && [ ! -f "$TA/remove" ]; }
}
# Remembers whether Tricky Addon was there last time; when it has just appeared while we were linked, switch the link off.
ta_check() {
  [ -d "$HOME_DIR" ] || return 0
  cur=0; ta_present && cur=1
  line1 "$TA_SEEN"; prev=$L1
  [ "$cur" = "$prev" ] || echo "$cur" > "$TA_SEEN"   # written only when it changed, not at every opening
  if [ "$cur" = 1 ] && [ "$prev" = 0 ] && want_link; then off >/dev/null; fi
  return 0
}

# none | ours | tricky | link | dir | other, into $K (kindv: no subshell) or printed (kind)
kindv() {
  if [ -L "$W" ]; then
    t=$(readlink "$W")
    case "$t" in
      "$WEBUI"|"$WEBUI"/|"$WEBROOT"|"$WEBROOT"/) K=ours ;;
      "$TA"/*) K=tricky ;;
      *) K='link' ;;
    esac
  elif [ -d "$W" ]; then K=dir
  elif [ -e "$W" ]; then K=other
  else K=none
  fi
}
kind() { kindv; echo "$K"; }

# Read one key from <dir>/module.prop with shell built-ins only (this runs while the WebUI opens).
_CR=$(printf '\r')
prop() { { while IFS= read -r _l || [ -n "$_l" ]; do case "$_l" in "$2="*) _l=${_l#*=}; printf '%s\n' "${_l%"$_CR"}"; return 0 ;; esac; done < "$1/module.prop"; } 2>/dev/null; return 0; }

dline() { sed -n 's/^description=//p' "$1" | head -n 1; }
setdesc() {
  [ -f "$OMK_PROP" ] || return 1
  tmp="$OMK_PROP.omk.$$"
  grep -v '^description=' "$OMK_PROP" > "$tmp" && printf 'description=%s\n' "$1" >> "$tmp" && { chmod "$(stat -c %a "$OMK_PROP" 2>/dev/null || echo 644)" "$tmp" 2>/dev/null; mv -f "$tmp" "$OMK_PROP"; }
  rc=$?; rm -f "$tmp"; return $rc
}
# Show "[<status>] <original description>" on OMK's card. If the description is not the one we wrote (OMK was updated),
# the current one becomes the new original.
desc_apply() {
  [ -f "$OMK_PROP" ] || return 0
  mkdir -p "$ST" && chmod 700 "$HOME_DIR" "$ST"
  cur=$(dline "$OMK_PROP"); last=$(cat "$ST/last_desc" 2>/dev/null)
  if [ ! -f "$ST/orig_desc" ] || [ "$cur" != "$last" ]; then printf '%s' "$cur" > "$ST/orig_desc"; fi
  new="[$1] $(cat "$ST/orig_desc")"
  [ "$cur" = "$new" ] || setdesc "$new"
  printf '%s' "$new" > "$ST/last_desc"
  icon_apply
}
# While linked, OMK's card also gets our logo as its WebUI icon (webuiIcon=, read by KernelSU for the "add to home screen"
# shortcut; the path is inside OMK's folder through the webroot link). Added only when OMK has none of its own, and
# removed again by desc_restore. Like the description, it is written with the status line (desc), never by on/sync, so
# an OMK update that rewrites module.prop gets it back at the next status refresh.
ICON_LINE="webuiIcon=webroot/logo.png"
icon_apply() {
  [ -f "$OMK_PROP" ] || return 0
  grep -q '^webuiIcon=' "$OMK_PROP" && return 0
  tmp="$OMK_PROP.omk.$$"
  cat "$OMK_PROP" > "$tmp" && { [ -z "$(tail -c 1 "$tmp")" ] || echo >> "$tmp"; } && echo "$ICON_LINE" >> "$tmp" && { chmod "$(stat -c %a "$OMK_PROP" 2>/dev/null || echo 644)" "$tmp" 2>/dev/null; mv -f "$tmp" "$OMK_PROP"; } && : > "$ST/icon_added"
  rm -f "$tmp"; return 0
}
icon_restore() {
  [ -f "$ST/icon_added" ] && [ -f "$OMK_PROP" ] || { rm -f "$ST/icon_added" 2>/dev/null; return 0; }
  if grep -qxF -- "$ICON_LINE" "$OMK_PROP"; then
    tmp="$OMK_PROP.omk.$$"
    grep -vxF -- "$ICON_LINE" "$OMK_PROP" > "$tmp" && { chmod "$(stat -c %a "$OMK_PROP" 2>/dev/null || echo 644)" "$tmp" 2>/dev/null; mv -f "$tmp" "$OMK_PROP"; }; rm -f "$tmp"
  fi
  rm -f "$ST/icon_added"; return 0
}
# Put the original description back, but only if the line is still the one we wrote.
desc_restore() {
  icon_restore
  [ -f "$ST/orig_desc" ] && [ -f "$OMK_PROP" ] || return 0
  [ "$(dline "$OMK_PROP")" = "$(cat "$ST/last_desc" 2>/dev/null)" ] && setdesc "$(cat "$ST/orig_desc")"
  return 0
}
# Called by status.sh with the status text.
desc() {
  kindv
  if want_link && [ "$K" = ours ]; then
    desc_apply "$1"
  else
    desc_restore; rm -f "$ST/orig_desc" "$ST/last_desc"
  fi
}

# The OMK module ships its own WebUI (a real folder, not a link from Tricky Addon or us).
own_webui() { kindv; [ "$K" = dir ] && [ -f "$W/index.html" ]; }
# We are on the card, and what we put aside was such a WebUI: it has to go back.
hidden_own() { kindv; [ "$K" = ours ] || return 1; line1 "$ST/orig_kind"; [ "$L1" = dir ] && [ -f "$ST/orig_dir/index.html" ]; }
# Give OMK's own WebUI its card back; ours returns to its own card. The wish to link (FLAG) stays as it is.
giveback() {
  desc_restore
  rm -f "$W"
  mv "$ST/orig_dir" "$W" || return 1
  to_webroot
  rm -rf "$ST"
  return 0
}

# Our files live in webui while linked. A real webroot folder (fresh install or update) replaces the old webui.
to_webui() {
  if [ -d "$WEBROOT" ] && [ ! -L "$WEBROOT" ]; then
    rm -rf "$OURS_DIR/webui.old.$$"
    [ -d "$WEBUI" ] && mv "$WEBUI" "$OURS_DIR/webui.old.$$"
    if mv "$WEBROOT" "$WEBUI"; then rm -rf "$OURS_DIR/webui.old.$$"
    else [ -d "$OURS_DIR/webui.old.$$" ] && mv "$OURS_DIR/webui.old.$$" "$WEBUI"; return 1; fi
  fi
  [ -f "$WEBUI/index.html" ]
}
# Back on our own card.
to_webroot() {
  if [ -d "$WEBUI" ]; then
    [ -L "$WEBROOT" ] && [ ! -e "$WEBROOT" ] && rm -f "$WEBROOT"
    if [ ! -e "$WEBROOT" ] && [ ! -L "$WEBROOT" ]; then mv "$WEBUI" "$WEBROOT"; else rm -rf "$WEBUI"; fi
  fi
  return 0
}

on() {
  [ -d "$OMK" ] || { echo "LINK_RESULT=noomk"; return 1; }
  [ -f "$WEBROOT/index.html" ] || [ -f "$WEBUI/index.html" ] || { echo "LINK_RESULT=noweb"; return 1; }
  k=$(kind)
  [ "$k" = other ] && { echo "LINK_RESULT=blocked"; return 1; }
  own_webui && { echo "LINK_RESULT=ownweb"; return 1; }
  mkdir -p "$ST" && chmod 700 "$HOME_DIR" "$ST"
  # remember what is on the card now (unless it is already ours)
  case "$k" in
    ours) ;;
    none) echo none > "$ST/orig_kind" ;;
    tricky|link) readlink "$W" > "$ST/orig_target"; echo link > "$ST/orig_kind" ;;
    dir) rm -rf "$ST/orig_dir"; mv "$W" "$ST/orig_dir" || { echo "LINK_RESULT=failed"; return 1; }; echo dir > "$ST/orig_kind" ;;
  esac
  _restore_orig() {
    [ -L "$W" ] && [ ! -e "$W" ] && rm -f "$W"
    case "$k" in
      dir) [ -d "$ST/orig_dir" ] && [ ! -e "$W" ] && [ ! -L "$W" ] && mv "$ST/orig_dir" "$W" ;;
      tricky|link) _ot=$(cat "$ST/orig_target" 2>/dev/null); [ -n "$_ot" ] && [ ! -e "$W" ] && [ ! -L "$W" ] && ln -s "$_ot" "$W" ;;
    esac
  }
  # our files into webui, then the link (undone if it cannot be made)
  to_webui || { _restore_orig; echo "LINK_RESULT=failed"; return 1; }
  rm -f "$W"
  if ! ln -s "$WEBUI" "$W"; then
    to_webroot
    _restore_orig
    echo "LINK_RESULT=failed"; return 1
  fi
  echo 1 > "$FLAG"
  echo "LINK_RESULT=ok"
}

off() {
  if [ -d "$HOME_DIR" ]; then echo 0 > "$FLAG"; fi
  desc_restore
  if [ "$(kind)" = ours ]; then
    rm -f "$W"
    case "$(cat "$ST/orig_kind" 2>/dev/null)" in
      dir)  [ -d "$ST/orig_dir" ] && [ ! -e "$W" ] && [ ! -L "$W" ] && mv "$ST/orig_dir" "$W" ;;
      link) t=$(cat "$ST/orig_target" 2>/dev/null)
            [ -n "$t" ] && [ -e "$t" ] && [ ! -e "$W" ] && [ ! -L "$W" ] && ln -s "$t" "$W" ;;
    esac
  fi
  to_webroot
  rm -rf "$ST"
  echo "LINK_RESULT=ok"
}

# At boot: if the link is wanted but something else is on the card now (OMK or Tricky Addon was updated), put ours back.
sync() {
  ta_check
  # OMK was installed from our installer / Main tab while it was still missing: link now that its folder exists
  if [ -f "$HOME_DIR/link_after_omk" ] && [ -d "$OMK" ]; then
    rm -f "$HOME_DIR/link_after_omk"
    [ "$(cat "$FLAG" 2>/dev/null)" = 0 ] || on >/dev/null
  fi
  # OMK's own WebUI was put aside by an older version (or before it shipped one): give it back
  if hidden_own; then giveback; return 0; fi
  # Installed while OMK brought its own WebUI (a fork) and nothing was chosen yet: the installer left this marker. Once the
  # card is free (switched to the original OMK), link, as the installer does for a free card. A choice made since wins.
  if [ -f "$HOME_DIR/link_when_free" ] && [ -d "$OMK" ] && [ "$(kind)" = none ]; then
    rm -f "$HOME_DIR/link_when_free"
    [ "$(cat "$FLAG" 2>/dev/null)" = 0 ] || on >/dev/null
    return 0
  fi
  [ "$(cat "$FLAG" 2>/dev/null)" = 1 ] || return 0
  # OMK ships its own WebUI: leave its card alone, ours stays reachable on its own card
  if own_webui; then to_webroot; return 0; fi
  # OMK is gone: our WebUI goes back on its own card so it stays reachable
  [ -d "$OMK" ] || { to_webroot; return 0; }
  [ "$(kind)" = ours ] && [ -f "$WEBUI/index.html" ] && [ ! -e "$WEBROOT" ] && [ "$(readlink "$W")" = "$WEBUI" ] || on
}

status() {
  ta_check
  if [ -d "$OMK" ]; then echo "LINK_OMK=present"; else echo "LINK_OMK=absent"; fi
  kindv; k=$K
  echo "LINK_KIND=$k"
  if [ "$k" = ours ] || [ "$k" = tricky ] || [ "$k" = link ]; then echo "LINK_TARGET=$t"; fi   # t: readlink in kindv
  if want_link; then echo "LINK_WANT=1"; else echo "LINK_WANT=0"; fi
  echo "LINK_ORIG=$(cat "$ST/orig_kind" 2>/dev/null || echo none)"
  # OMK has a WebUI of its own (LINK_OWN=1), or it is still put aside and "sync" gives it back (LINK_OWN=hidden)
  if own_webui; then echo "LINK_OWN=1"; elif hidden_own; then echo "LINK_OWN=hidden"; else echo "LINK_OWN=0"; fi
  if [ -f "$MODS/omk_control/remove" ]; then echo "SELF_STATE=removing"; else echo "SELF_STATE=installed"; fi
  if [ -d "$TA" ] || ta_present; then
    if [ -f "$TA/remove" ]; then s=removing; elif [ -f "$TA/disable" ]; then s=disabled; else s=installed; fi
    echo "TA_STATE=$s"
    TAD="$TA"; [ -d "$TA" ] || TAD="$ADB/modules_update/TA_utl"
    echo "TA_VERSION=$(prop "$TAD" version)"
    echo "TA_NAME=$(prop "$TAD" name)"
  else
    echo "TA_STATE=absent"
  fi
}

# (the state after the step is only looked up for the debug log while it is on)
dbg() { [ -f "$HOME_DIR/debug_log" ] && dlog link "$1 -> $(kind)"; return 0; }
case "$1" in
  on)        on; dbg on ;;
  off)       off; dbg off ;;
  sync)      sync; dbg sync ;;
  desc)      desc "$2" ;;
  *)         status ;;
esac
exit 0
