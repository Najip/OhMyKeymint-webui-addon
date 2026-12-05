#!/system/bin/sh
# Updates this module from a release zip. Used by the WebUI ("This module" card on the Main tab).
# Usage: sh selfupdate.sh fetch <https url of the release zip> [sha256 from GitHub] | install [zip] | remove | keep
#   fetch   downloads the zip (only from this addon's own GitHub releases) and checks that it is this module
#   install runs the manager's own installer on the zip (KernelSU, APatch or Magisk). The installer is told not to ask
#           any volume key questions (marker file auto_update): it keeps what you chose before.
#   remove  marks this module for removal at the next reboot (the manager runs uninstall.sh then; that puts the Oh My
#           Keymint card back as it was). keep undoes that.
#   omk-fetch <url> [sha256] | omk-install   the same for Oh My Keymint itself (qwq233's original only: id, author and
#           update link are checked). Its native service is only replaced at the next boot, so it always ends in "reboot".
# Prints UPD_RESULT=... lines (after install also UPD_APPLY=hot|reboot); the installer's own output is in /data/adb/omk_control/update.log.
ADB="${OMK_TEST_ADB:-/data/adb}"
TMPD="${OMK_TEST_TMP:-/data/local/tmp}"
HOME_DIR="$ADB/omk_control"
dlog() { [ -f "$HOME_DIR/debug_log" ] && printf '%s %s: %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$1" "$2" >> "$HOME_DIR/debug.log"; return 0; }
LIVE="$ADB/modules/omk_control"
ZIP="$TMPD/omk_control_update.zip"
LOG="$HOME_DIR/update.log"
# Live progress for the WebUI (it reads this file while an update runs): what the downloader tries, then the installer's
# own output as it comes. Kept after the update, so a failure can be read and reported.
PROG="$HOME_DIR/update.progress"
BASE="https://github.com/Najip/OhMyKeymint-webui-addon/releases/download/"
WHAT=self
case "$1" in
  omk-*)
    WHAT=omk
    ZIP="$TMPD/omk_original_update.zip"
    BASE="https://github.com/qwq233/OhMyKeymint/releases/download/"
    LOG="$HOME_DIR/omk_update.log" ;;
  sbh-*)
    # the patched OMK (omk-sbh): an Oh My Keymint build with mask_strongbox_feature, published on THIS
    # addon's own releases (default BASE above), not qwq233's. Installs like OMK: replaced at next boot.
    WHAT=sbh
    ZIP="$TMPD/omk_sbh_update.zip"
    LOG="$HOME_DIR/omk_update.log" ;;
esac

# Downloader. Stock Android has no curl or wget for shell scripts, so the first choice is our own tiny downloader
# (bin/dl.jar, source in tools/dl): it runs with Android's app_process and uses the phone's own HTTPS stack and
# certificates. Then curl, then the busybox of the root manager (KernelSU, APatch, Magisk) and a wget on the PATH.
# On failure DL_ERR says what each one answered.
DL_JAR="${DL_JAR:-${0%/*}/bin/dl.jar}"
DL_APP="${DL_APP:-/system/bin/app_process}"
dl_tools() {
  [ -f "$DL_JAR" ] && [ -x "$DL_APP" ] && echo dex
  command -v curl >/dev/null 2>&1 && echo curl
  for _b in /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/magisk/busybox $(command -v busybox 2>/dev/null); do
    [ -x "$_b" ] && echo "$_b"
  done
  command -v wget >/dev/null 2>&1 && echo wget
}
dl_get() {  # url out [accept]: 0 when the file arrived and is not empty
  DL_ERR=""
  for _t in $(dl_tools); do
    rm -f "$2"
    [ -n "$DL_LOG" ] && echo "  trying ${_t##*/}..." >> "$DL_LOG"
    case "$_t" in
      dex)  _e=$(CLASSPATH="$DL_JAR" "$DL_APP" /system/bin najip.dl.Main "$1" "$2" "${3:-*/*}" 2>&1)
            # A name lookup can fail once (network just woke up or switched): wait 2 s and try once more.
            if [ ! -s "$2" ] && printf '%s' "$_e" | grep -q 'UnknownHostException'; then
              [ -n "$DL_LOG" ] && echo "  dex: name lookup failed, trying again in 2 s..." >> "$DL_LOG"
              sleep 2; rm -f "$2"
              _e=$(CLASSPATH="$DL_JAR" "$DL_APP" /system/bin najip.dl.Main "$1" "$2" "${3:-*/*}" 2>&1)
            fi ;;
      curl) _e=$(curl -fsSL --connect-timeout 15 --max-time 180 ${3:+-H "Accept: $3"} -o "$2" "$1" 2>&1) ;;
      wget) _e=$(wget -q -T 30 -O "$2" "$1" 2>&1) ;;
      *)    _e=$("$_t" wget -q -T 30 -O "$2" "$1" 2>&1) ;;
    esac
    [ -s "$2" ] && { [ -n "$DL_LOG" ] && echo "  ${_t##*/}: ok" >> "$DL_LOG"; return 0; }
    DL_ERR="$DL_ERR${DL_ERR:+; }${_t##*/}: $(printf '%s' "$_e" | grep -v '^DL_OK' | tail -n 1 | cut -c1-80)"
    [ -n "$DL_LOG" ] && echo "  ${_t##*/} failed: $(printf '%s' "$_e" | grep -v '^DL_OK' | tail -n 1 | cut -c1-120)" >> "$DL_LOG"
  done
  rm -f "$2"; [ -n "$DL_ERR" ] || DL_ERR="no downloader"; return 1
}

# SHA-256 of a file (toybox or the root manager's busybox), empty when no tool is there.
sha_of() {
  for _s in sha256sum /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/magisk/busybox; do
    case "$_s" in sha256sum) command -v sha256sum >/dev/null 2>&1 || continue; _h=$(sha256sum "$1" 2>/dev/null) ;;
      *) [ -x "$_s" ] || continue; _h=$("$_s" sha256sum "$1" 2>/dev/null) ;; esac
    _h=${_h%% *}; [ ${#_h} -eq 64 ] && { echo "$_h"; return 0; }
  done
  return 1
}

is_ours() {
  [ -f "$1" ] || return 1
  if [ "$WHAT" = sbh ]; then
    # patched OMK build: must still be an Oh My Keymint module; author is the upstream name or Najip's build
    p=$(unzip -p "$1" module.prop 2>/dev/null | tr -d '\r') || return 1
    printf '%s\n' "$p" | grep -q '^id=oh_my_keymint$' || return 1
    printf '%s\n' "$p" | grep -qE '^author=(James Clef|qwq233|Najip)$'
    return
  fi
  if [ "$WHAT" = omk ]; then
    p=$(unzip -p "$1" module.prop 2>/dev/null | tr -d '\r') || return 1
    printf '%s\n' "$p" | grep -q '^id=oh_my_keymint$' || return 1
    printf '%s\n' "$p" | grep -qE '^author=(James Clef|qwq233)$' || return 1
    printf '%s\n' "$p" | tr 'A-Z' 'a-z' | grep -q '^updatejson=https://raw.githubusercontent.com/qwq233/ohmykeymint/'
    return
  fi
  unzip -p "$1" module.prop 2>/dev/null | tr -d '\r' | grep -q '^id=omk_control$'
}
OURS_TXT="this module (id omk_control)"; [ "$WHAT" = omk ] && OURS_TXT="the original Oh My Keymint (id, author and update link checked)"
[ "$WHAT" = sbh ] && OURS_TXT="the patched Oh My Keymint (omk-sbh: id and author checked)"

manager() {
  if [ -n "$OMK_TEST_MANAGER" ]; then echo "$OMK_TEST_MANAGER"; return; fi
  for k in /data/adb/ksud /data/adb/ksu/bin/ksud; do [ -x "$k" ] && { echo "$k module install"; return; }; done
  for a in /data/adb/apd /data/adb/ap/bin/apd; do [ -x "$a" ] && { echo "$a module install"; return; }; done
  command -v magisk >/dev/null 2>&1 && echo "magisk --install-module"
}

fetch() {
  case "$1" in "$BASE"*.zip) ;; *) echo "UPD_RESULT=badurl"; return 1 ;; esac
  case "$1" in *[!A-Za-z0-9._/:+-]*) echo "UPD_RESULT=badurl"; return 1 ;; esac
  rm -f "$ZIP" "$ZIP.part"; mkdir -p "$TMPD" "$HOME_DIR"
  { echo "- Downloading ${1##*/}"; echo "  from ${1%/*}"; } > "$PROG"
  [ -n "$(dl_tools)" ] || { echo "! No downloader found on this phone" >> "$PROG"; echo "UPD_RESULT=nodownloader"; return 1; }
  DL_LOG="$PROG"
  dl_get "$1" "$ZIP" || { rm -f "$ZIP"; echo "! Download failed" >> "$PROG"; echo "UPD_DETAIL=$DL_ERR"; echo "UPD_RESULT=nodownload"; return 1; }
  echo "- Downloaded $(wc -c < "$ZIP" 2>/dev/null | tr -d ' ') bytes" >> "$PROG"
  # Compare with the SHA-256 GitHub publishes for this file (passed in by the WebUI), when there is one.
  want=$(printf '%s' "$2" | sed 's/^sha256://' | tr 'A-F' 'a-f')
  if [ ${#want} -eq 64 ] && [ -z "$(printf '%s' "$want" | tr -d '0-9a-f')" ]; then
    got=$(sha_of "$ZIP")
    if [ -z "$got" ]; then echo "  (no sha256sum on this phone: checksum not checked)" >> "$PROG"
    elif [ "$got" = "$want" ]; then echo "- SHA-256 matches GitHub: ${got%"${got#????????????????}"}..." >> "$PROG"
    else
      rm -f "$ZIP"
      { echo "! SHA-256 does not match GitHub, the file was deleted"; echo "  GitHub:     $want"; echo "  downloaded: $got"; } >> "$PROG"
      echo "UPD_DETAIL=checksum mismatch"; echo "UPD_RESULT=badhash"; return 1
    fi
  fi
  is_ours "$ZIP" || { rm -f "$ZIP"; echo "! The file is not $OURS_TXT (wrong or damaged zip)" >> "$PROG"; echo "UPD_RESULT=badzip"; return 1; }
  echo "- Checked: it is $OURS_TXT" >> "$PROG"
  echo "UPD_ZIP=$ZIP"; echo "UPD_RESULT=ok"
}

install_zip() {
  z="${1:-$ZIP}"
  is_ours "$z" || { echo "! The file is not $OURS_TXT" >> "$PROG"; echo "UPD_RESULT=badzip"; return 1; }
  case "$WHAT" in omk|sbh) install_omk "$z"; return ;; esac
  m=$(manager); [ -n "$m" ] || { echo "! No root manager installer found (KernelSU, APatch or Magisk)" >> "$PROG"; echo "UPD_RESULT=nomanager"; return 1; }
  mkdir -p "$HOME_DIR" && chmod 700 "$HOME_DIR"
  : > "$HOME_DIR/auto_update"
  rm -f "$HOME_DIR/install_state" "$HOME_DIR/update.rc"
  echo "- Installing with ${m%% *}" >> "$PROG"
  # the installer's output goes to update.log and, line by line, to the live progress file
  { $m "$z" 2>&1; echo $? > "$HOME_DIR/update.rc"; } | tee "$LOG" >> "$PROG"
  rc=$(cat "$HOME_DIR/update.rc" 2>/dev/null); rm -f "$HOME_DIR/update.rc"; [ -n "$rc" ] || rc=1
  rm -f "$HOME_DIR/auto_update"
  [ "$z" = "$ZIP" ] && rm -f "$ZIP"
  if [ $rc -eq 0 ]; then
    # customize.sh of the new version says how it ended: hot (live now) or reboot. If it did not say, a pending
    # manager marker on the live module means the install is only finished at the next boot.
    st=$(cat "$HOME_DIR/install_state" 2>/dev/null)
    case "$st" in hot|reboot) ;; *) if [ -f "$LIVE/update" ]; then st=reboot; else st=hot; fi ;; esac
    # Hot install: customize.sh finishes in the background (removes the manager's update marker and the staged copy).
    # Wait for that here, so closing the manager afterwards cannot cut it off.
    if [ "$st" = hot ]; then
      echo "- Finishing the hot install..." >> "$PROG"
      n=0
      while { [ -f "$LIVE/update" ] || [ -d "$ADB/modules_update/omk_control" ]; } && [ "$n" -lt 20 ]; do sleep 1; n=$((n + 1)); done
    fi
    if [ "$st" = hot ]; then echo "- Done: live now, no reboot needed" >> "$PROG"; else echo "- Done: reboot to finish" >> "$PROG"; fi
    echo "UPD_APPLY=$st"
    echo "UPD_RESULT=ok"
  else echo "! The installer failed (exit code $rc), see the lines above" >> "$PROG"; echo "UPD_RESULT=failed"; return 1; fi
}

# Oh My Keymint: the manager's installer, output to omk_update.log and the live progress file. No marker, no hot install:
# OMK's service is replaced at the next boot.
install_omk() {
  m=$(manager); [ -n "$m" ] || { echo "! No root manager installer found (KernelSU, APatch or Magisk)" >> "$PROG"; echo "UPD_RESULT=nomanager"; return 1; }
  mkdir -p "$HOME_DIR" && chmod 700 "$HOME_DIR"
  rm -f "$HOME_DIR/update.rc"
  echo "- Installing Oh My Keymint with ${m%% *}" >> "$PROG"
  { $m "$1" 2>&1; echo $? > "$HOME_DIR/update.rc"; } | tee "$LOG" >> "$PROG"
  rc=$(cat "$HOME_DIR/update.rc" 2>/dev/null); rm -f "$HOME_DIR/update.rc"; [ -n "$rc" ] || rc=1
  [ "$1" = "$ZIP" ] && rm -f "$ZIP"
  if [ "$rc" -eq 0 ]; then
    echo "- Done: Oh My Keymint is updated at the next reboot" >> "$PROG"
    echo "UPD_APPLY=reboot"; echo "UPD_RESULT=ok"
  else echo "! The installer failed (exit code $rc), see the lines above" >> "$PROG"; echo "UPD_RESULT=failed"; return 1; fi
}

case "$1" in
  omk-fetch)   r=$(fetch "$2" "$3"); echo "$r"; dlog omk-update "fetch -> $(printf '%s' "$r" | tr '\n' ' ')" ;;
  omk-install) r=$(install_zip "$2"); echo "$r"; dlog omk-update "install -> $(printf '%s' "$r" | tr '\n' ' ')" ;;
  sbh-fetch)   r=$(fetch "$2" "$3"); echo "$r"; dlog sbh-update "fetch -> $(printf '%s' "$r" | tr '\n' ' ')" ;;
  sbh-install) r=$(install_zip "$2"); echo "$r"; dlog sbh-update "install -> $(printf '%s' "$r" | tr '\n' ' ')" ;;
  fetch)   r=$(fetch "$2" "$3"); echo "$r"; dlog update "fetch -> $(printf '%s' "$r" | tr '\n' ' ')" ;;
  install) r=$(install_zip "$2"); echo "$r"; dlog update "install -> $(printf '%s' "$r" | tr '\n' ' ')" ;;
  remove)  [ -d "$LIVE" ] && : > "$LIVE/remove" && echo "UPD_RESULT=ok" || echo "UPD_RESULT=failed" ;;
  keep)    rm -f "$LIVE/remove"; echo "UPD_RESULT=ok" ;;
  tools)   dl_tools ;;
  *)       echo "usage: selfupdate.sh fetch <url> | install [zip] | remove | keep" ;;
esac
exit 0
