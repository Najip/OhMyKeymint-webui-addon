#!/system/bin/sh
# Updates this module from a release zip. Used by the WebUI ("This module" card on the Main tab).
# Usage: sh selfupdate.sh fetch <https url of the release zip> [sha256 from GitHub] | install [zip] | remove | keep
#   fetch   downloads the zip (only from this addon's own GitHub releases) and checks that it is this module
#   install runs the manager's own installer on the zip (KernelSU, APatch or Magisk). The installer is told not to ask
#           any volume key questions (marker file auto_update): it keeps what you chose before.
#   remove  marks this module for removal at the next reboot (the manager runs uninstall.sh then; that puts the Oh My
#           Keymint card back as it was). keep undoes that.
#   omk-fetch <url> [sha256] | omk-install   the same for Oh My Keymint itself: qwq233's original (id, author and update
#           link checked), from his releases or from the daily Canary build of his code (Najip/OhMyKeymint, "Canary").
#           Applied live through OMK's own restart (UPD_APPLY=hot) unless a part that only runs at boot changed or it was
#           not running (UPD_APPLY=reboot, UPD_WHY=boot|stopped|staged|restart). See omk_live.
#   omk-revert | pif-revert [installed id] | prev omk|pif   go back to the version that the last update replaced (a copy
#           of its module folder is kept before each update, see keep_prev); prev prints PREV_ID/PREV_VERSION of it.
#   pif-use <id> <ids...>   which installed provider runs (see pif_pick.sh: live when PIF Inject and Fork)
#   pif-keep <id>           take back a removal of that provider that is waiting for the next reboot
#   pif-fetch <url> [sha256] | pif-install [zip] [installed id] [off|switch|replace]   the same for the Play Integrity
#           provider (Play Integrity tab): PIF Inject by KOWX712 or Play Integrity Fork by osm0sis, from the maintainer's
#           own releases or from the daily Canary build of the forks Najip/PlayIntegrityFix and Najip-dev/PlayIntegrityFork.
#           Applied live (UPD_APPLY=hot: files in place, Play services and the Play Store restarted) unless its Zygisk
#           code changed or its module id did (UPD_APPLY=reboot, UPD_WHY=zygisk|id|staged|replace). See pif_live and
#           pif_swap. A provider that is not installed yet, next to the one that runs:
#             off      it is kept beside it (paused where the two can be switched live, else switched off): UPD_WHY=off
#             switch   it takes over at the next reboot and the other is switched off then: UPD_WHY=switch
#           replace: the zip carries the module id of another installed provider and may take its place. Without it
#           such a zip is refused (UPD_RESULT=clash) and nothing is installed.
# Prints UPD_RESULT=... lines (after install also UPD_APPLY=hot|reboot); the installer's own output is in /data/adb/omk_control/update.log.
ADB="${OMK_TEST_ADB:-/data/adb}"
HOME_DIR="$ADB/omk_control"
TMPD="${OMK_TEST_TMP:-$HOME_DIR/tmp}"
D="${0%/*}"; [ "$D" = "$0" ] && D=.
safe_id() { case "$1" in ''|.|..|-*|*[!A-Za-z0-9._-]*) return 1 ;; esac; return 0; }
# $2 may be several lines (a step's answer): they are joined here, and only while the debug log is on
dlog() {
  [ -f "$HOME_DIR/debug_log" ] || return 0
  printf '%s %s: %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$1" "$(printf '%s' "$2" | tr '\n' ' ')" >> "$HOME_DIR/debug.log"
  _sz=$(wc -c < "$HOME_DIR/debug.log" 2>/dev/null | tr -d ' ')
  case "$_sz" in ''|*[!0-9]*) return 0 ;; esac
  [ "$_sz" -gt 200000 ] && { tail -n 1500 "$HOME_DIR/debug.log" > "$HOME_DIR/debug.log.$$.tmp" && mv -f "$HOME_DIR/debug.log.$$.tmp" "$HOME_DIR/debug.log" || rm -f "$HOME_DIR/debug.log.$$.tmp"; }
  return 0
}
LIVE="$ADB/modules/omk_control"
ZIP="$TMPD/omk_control_update.zip"
LOG="$HOME_DIR/update.log"
# Live progress for the WebUI (it reads this file while an update runs): what the downloader tries, then the installer's
# own output as it comes. Kept after the update, so a failure can be read and reported.
PROG="$HOME_DIR/update.progress"
BASE="https://github.com/Najip/OhMyKeymint-webui-addon/releases/download/"
WHAT=self
case "$1" in omk-*)
  WHAT=omk
  ZIP="$TMPD/omk_original_update.zip"
  BASE="https://github.com/qwq233/OhMyKeymint/releases/download/"
  LOG="$HOME_DIR/omk_update.log" ;;
pif-*)
  WHAT=pif
  ZIP="$TMPD/omk_pif_update.zip"
  LOG="$HOME_DIR/pif_update.log" ;;
esac
# Where a Play Integrity provider zip may come from, and which module id it must carry (set by url_ok).
PIF_WANT=""

# Downloader. Stock Android has no curl or wget for shell scripts, so the first choice is our own tiny downloader
# (bin/dl.jar, source in tools/dl): it runs with Android's app_process and uses the phone's own HTTPS stack and
# certificates. Then curl, then the busybox of the root manager (KernelSU, APatch, Magisk) and a wget on the PATH.
# On failure DL_ERR says what each one answered.
DL_JAR="${DL_JAR:-$D/bin/dl.jar}"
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
      dex)  _e=$(CLASSPATH="$DL_JAR" "$DL_APP" /system/bin najip.dl.Main "$1" "$2" "${3:-*/*}" 2>&1); _rc=$?
            # A name lookup can fail once (network just woke up or switched): wait 2 s and try once more.
            if { [ "$_rc" -ne 0 ] || [ ! -s "$2" ]; } && printf '%s' "$_e" | grep -q 'UnknownHostException'; then
              [ -n "$DL_LOG" ] && echo "  dex: name lookup failed, trying again in 2 s..." >> "$DL_LOG"
              sleep 2; rm -f "$2"
              _e=$(CLASSPATH="$DL_JAR" "$DL_APP" /system/bin najip.dl.Main "$1" "$2" "${3:-*/*}" 2>&1); _rc=$?
            fi ;;
      curl) _e=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 180 ${3:+-H "Accept: $3"} -o "$2" -- "$1" 2>&1); _rc=$? ;;
      wget) _e=$(wget -q -T 30 -O "$2" -- "$1" 2>&1); _rc=$? ;;
      *)    _e=$("$_t" wget -q -T 30 -O "$2" -- "$1" 2>&1); _rc=$? ;;
    esac
    [ "$_rc" -eq 0 ] && [ -s "$2" ] && { [ -n "$DL_LOG" ] && echo "  ${_t##*/}: ok" >> "$DL_LOG"; return 0; }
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
  if [ "$WHAT" = omk ]; then
    p=$(unzip -p "$1" module.prop 2>/dev/null | tr -d '\r') || return 1
    printf '%s\n' "$p" | grep -q '^id=oh_my_keymint$' || return 1
    printf '%s\n' "$p" | grep -qE '^author=(James Clef|qwq233)$' || return 1
    printf '%s\n' "$p" | tr 'A-Z' 'a-z' | grep -qE '^updatejson=(https://raw.githubusercontent.com/qwq233/ohmykeymint/|https://github.com/najip/ohmykeymint/releases/download/canary/)'
    return
  fi
    [ "$WHAT" = pif ] && { is_pif "$1"; return; }
  unzip -p "$1" module.prop 2>/dev/null | tr -d '\r' | grep -q '^id=omk_control$'
}
OURS_TXT="this module (id omk_control)"; [ "$WHAT" = omk ] && OURS_TXT="the original Oh My Keymint or its Canary build (id, author and update link checked)"
[ "$WHAT" = pif ] && OURS_TXT="PIF Inject (KOWX712) or Play Integrity Fork (osm0sis), or their Canary build (id, name and update link checked)"

# A Play Integrity provider zip: a known id (the one its download address belongs to, when known), "Play Integrity" in
# its name, and, when it has an update link, one of the maintainer's own or the Canary channel's. osm0sis moved Play
# Integrity Fork from id playintegrityfix to playintegrityfork after v19, so both ids count for his builds.
is_pif() {
  p=$(unzip -p "$1" module.prop 2>/dev/null | tr -d '\r') || return 1
  _id=$(printf '%s\n' "$p" | sed -n 's/^id=//p' | head -n 1)
  case "$_id" in playintegrityfix|playintegrityfork) ;; *) return 1 ;; esac
  case "$PIF_WANT" in "") ;; *" $_id "*) ;; *) return 1 ;; esac
  printf '%s\n' "$p" | grep -qi '^name=.*play integrity' || return 1
  _uj=$(printf '%s\n' "$p" | sed -n 's/^updateJson=//p' | head -n 1 | tr 'A-Z' 'a-z')
  case "$_uj" in
    ""|https://fastly.jsdelivr.net/gh/kowx712/playintegrityfix@*|https://cdn.jsdelivr.net/gh/kowx712/playintegrityfix@*) ;;
    https://raw.githubusercontent.com/kowx712/playintegrityfix/*|https://raw.githubusercontent.com/osm0sis/playintegrityfork/*) ;;
    https://github.com/najip/playintegrityfix/releases/download/canary/*) ;;
    https://github.com/najip-dev/playintegrityfork/releases/download/canary/*) ;;
    # a Canary built before the fork moved to Najip-dev (GitHub redirects the old address to it)
    https://github.com/androidgamingwiki/playintegrityfork/releases/download/canary/*) ;;
    *) return 1 ;;
  esac
}

# The download address: only from the releases of this addon, of qwq233's OMK, or (pif) of the two providers and their
# Canary forks. Safe characters only (it is passed on to a shell).
url_ok() {
  case "$1" in *[!A-Za-z0-9._/:+-]*) return 1 ;; esac
  _rest=${1#https://}
  [ "$_rest" != "$1" ] || return 1
  case "$_rest" in *//*|*../*|*/..|..|*/./*|*/.) return 1 ;; esac
  if [ "$WHAT" = pif ]; then
    case "$1" in
      https://github.com/KOWX712/PlayIntegrityFix/releases/download/*/*.zip|https://github.com/Najip/PlayIntegrityFix/releases/download/Canary/*.zip)
        PIF_WANT=" playintegrityfix " ;;
      https://github.com/osm0sis/PlayIntegrityFork/releases/download/*/*.zip|https://github.com/Najip-dev/PlayIntegrityFork/releases/download/Canary/*.zip)
        PIF_WANT=" playintegrityfix playintegrityfork " ;;
      *) return 1 ;;
    esac
    return 0
  fi
  case "$1" in "$BASE"*/*.zip) return 0 ;; esac
  [ "$WHAT" = omk ] && case "$1" in https://github.com/Najip/OhMyKeymint/releases/download/Canary/*.zip) return 0 ;; esac
  return 1
}

manager() {
  if [ -n "$OMK_TEST_MANAGER" ]; then echo "$OMK_TEST_MANAGER"; return; fi
  for k in /data/adb/ksud /data/adb/ksu/bin/ksud; do [ -x "$k" ] && { echo "$k module install"; return; }; done
  for a in /data/adb/apd /data/adb/ap/bin/apd; do [ -x "$a" ] && { echo "$a module install"; return; }; done
  command -v magisk >/dev/null 2>&1 && echo "magisk --install-module"
}

fetch() {
  url_ok "$1" || { echo "UPD_RESULT=badurl"; return 1; }
  rm -f "$ZIP" "$ZIP.part" "$ZIP.sha256"; mkdir -p "$TMPD" "$HOME_DIR" && chmod 700 "$HOME_DIR" "$TMPD" 2>/dev/null
  { echo "- Downloading ${1##*/}"; echo "  from ${1%/*}"; } > "$PROG"
  [ -n "$(dl_tools)" ] || { echo "! No downloader found on this phone" >> "$PROG"; echo "UPD_RESULT=nodownloader"; return 1; }
  DL_LOG="$PROG"
  dl_get "$1" "$ZIP" || { rm -f "$ZIP"; echo "! Download failed" >> "$PROG"; echo "UPD_DETAIL=$DL_ERR"; echo "UPD_RESULT=nodownload"; return 1; }
  echo "- Downloaded $(wc -c < "$ZIP" 2>/dev/null | tr -d ' ') bytes" >> "$PROG"
  # Compare with the SHA-256 GitHub publishes for this file (passed in by the WebUI), when there is one.
  want=$(printf '%s' "$2" | sed 's/^sha256://' | tr 'A-F' 'a-f')
  got=""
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
  [ -n "$got" ] || got=$(sha_of "$ZIP" 2>/dev/null)
  [ -n "$got" ] && ( umask 077; printf '%s\n' "$got" > "$ZIP.sha256" )
  echo "- Checked: it is $OURS_TXT" >> "$PROG"
  echo "UPD_ZIP=$ZIP"; echo "UPD_RESULT=ok"
}

install_zip() {
  z="${1:-$ZIP}"
  if [ "$z" = "$ZIP" ] && [ -f "$ZIP.sha256" ]; then
    _exp=$(head -n 1 "$ZIP.sha256" 2>/dev/null)
    _got=$(sha_of "$z" 2>/dev/null)
    if [ -n "$_exp" ] && [ -n "$_got" ] && [ "$_got" != "$_exp" ]; then
      rm -f "$ZIP" "$ZIP.sha256"
      echo "! The downloaded file changed before install and was deleted" >> "$PROG"
      echo "UPD_RESULT=badhash"; return 1
    fi
  fi
  is_ours "$z" || { [ "$z" = "$ZIP" ] && rm -f "$ZIP.sha256"; echo "! The file is not $OURS_TXT" >> "$PROG"; echo "UPD_RESULT=badzip"; return 1; }
  [ "$WHAT" = omk ] && { install_omk "$z"; return; }
  [ "$WHAT" = pif ] && { install_pif "$z" "$2" "$3"; return; }
  m=$(manager); [ -n "$m" ] || { echo "! No root manager installer found (KernelSU, APatch or Magisk)" >> "$PROG"; echo "UPD_RESULT=nomanager"; return 1; }
  mkdir -p "$HOME_DIR" && chmod 700 "$HOME_DIR"
  _rcf="$HOME_DIR/update.$$.rc"
  trap 'rm -f "$HOME_DIR/auto_update" "$_rcf"; exit 130' INT TERM HUP
  : > "$HOME_DIR/auto_update"
  rm -f "$HOME_DIR/install_state" "$_rcf"
  echo "- Installing with ${m%% *}" >> "$PROG"
  # the installer's output goes to update.log and, line by line, to the live progress file
  { $m "$z" 2>&1; echo $? > "$_rcf"; } | tee "$LOG" >> "$PROG"
  rc=$(cat "$_rcf" 2>/dev/null); rm -f "$_rcf"; [ -n "$rc" ] || rc=1
  rm -f "$HOME_DIR/auto_update"
  trap - INT TERM HUP
  [ "$z" = "$ZIP" ] && rm -f "$ZIP" "$ZIP.sha256"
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
  _rcf="$HOME_DIR/update.$$.rc"
  trap 'rm -f "$_rcf"; exit 130' INT TERM HUP
  rm -f "$_rcf"
  echo "- Installing Oh My Keymint with ${m%% *}" >> "$PROG"
  keep_prev omk oh_my_keymint
  { $m "$1" 2>&1; echo $? > "$_rcf"; } | tee "$LOG" >> "$PROG"
  rc=$(cat "$_rcf" 2>/dev/null); rm -f "$_rcf"; [ -n "$rc" ] || rc=1
  trap - INT TERM HUP
  [ "$1" = "$ZIP" ] && rm -f "$ZIP" "$ZIP.sha256"
  if [ "$rc" -eq 0 ]; then
    _why=$(omk_live)
    if [ -z "$_why" ]; then
      echo "- Done: live now, no reboot needed" >> "$PROG"
      echo "UPD_APPLY=hot"
    else
      case "$_why" in
        boot)    echo "- A part that only runs at boot changed: Oh My Keymint is updated at the next reboot" >> "$PROG" ;;
        restart) echo "- Oh My Keymint did not take the restart: it is updated at the next reboot" >> "$PROG" ;;
        *)       echo "- Done: Oh My Keymint is updated at the next reboot" >> "$PROG" ;;
      esac
      echo "UPD_APPLY=reboot"; echo "UPD_WHY=$_why"
    fi
    echo "UPD_RESULT=ok"
  else echo "! The installer failed (exit code $rc), see the lines above" >> "$PROG"; echo "UPD_RESULT=failed"; return 1; fi
}

# Apply an Oh My Keymint update without a reboot, the way qwq233's own hot-update tool does: OMK's daemons
# (daemon, daemon-injector) restart KeyMint and the keystore injector when /data/adb/omk/restart.all appears, and start
# the binary from the module folder again. What only runs at boot (sepolicy.rule, post-fs-data.sh, service.sh and the
# two daemon scripts themselves) must be byte for byte the same, and OMK must be running; then the manager's staged copy
# is put in place, its pending-update marker cleared, and the restart asked for and waited for (the daemons remove the
# marker files when they take them). Prints nothing when applied live, else why not: staged | boot | stopped | copy |
# restart.
omk_live() {
  _on="$ADB/modules_update/oh_my_keymint"; _ol="$ADB/modules/oh_my_keymint"; _os="$ADB/omk"
  [ -d "$_on" ] && [ -d "$_ol" ] || { echo staged; return 0; }
  for _f in sepolicy.rule post-fs-data.sh service.sh daemon daemon-injector; do
    if [ -f "$_on/$_f" ] || [ -f "$_ol/$_f" ]; then cmp -s "$_on/$_f" "$_ol/$_f" || { echo boot; return 0; }; fi
  done
  _pid=$(cat "$_os/keymint-daemon.pid" 2>/dev/null)
  case "$_pid" in ''|0|*[!0-9]*) echo stopped; return 0 ;; esac
  kill -0 "$_pid" 2>/dev/null || { echo stopped; return 0; }
  cp -af "$_on/." "$_ol/" 2>/dev/null || { echo copy; return 0; }
  rm -rf "$_on"; rm -f "$_ol/update"
  echo "- Its boot parts are unchanged: applied live" >> "$PROG"
  [ -f "$_os/keymint" ] && echo "  note: /data/adb/omk/keymint overrides the module's own KeyMint binary" >> "$PROG"
  : > "$_os/restart.all"
  _n=0
  while { [ -f "$_os/restart.all" ] || [ -f "$_os/restart.keymint" ] || [ -f "$_os/restart.injector" ]; } && [ "$_n" -lt "${OMK_RESTART_WAIT:-20}" ]; do
    sleep 1; _n=$((_n + 1))
  done
  if [ -f "$_os/restart.all" ] || [ -f "$_os/restart.keymint" ] || [ -f "$_os/restart.injector" ]; then echo restart; return 0; fi
  echo "- Restarted KeyMint and the keystore injector" >> "$PROG"
  return 0
}

# Play Integrity provider: the manager's installer, output to pif_update.log and the live progress file. Then applied
# live when it can be (pif_live), else it starts at the next boot. $1 zip, $2 the id installed now, $3 off|switch|replace.
pif_kind() {  # inject | fork | other, from a module.prop text (the rules of pif_check.sh)
  case "$(printf '%s\n' "$1" | sed -n -e 's/^name=//p' -e 's/^author=//p' -e 's/^updateJson=//p' | tr '\n' ' ')" in
    *[Ii][Nn][Jj][Ee][Cc][Tt]*) echo inject ;;
    *[Oo][Ss][Mm]0[Ss][Ii][Ss]*|*[Ff][Oo][Rr][Kk]*) echo fork ;;
    *) echo other ;;
  esac
}
install_pif() {
  if [ -n "$2" ] && ! safe_id "$2"; then echo "UPD_RESULT=failed"; return 1; fi
  m=$(manager); [ -n "$m" ] || { echo "! No root manager installer found (KernelSU, APatch or Magisk)" >> "$PROG"; echo "UPD_RESULT=nomanager"; return 1; }
  mkdir -p "$HOME_DIR" && chmod 700 "$HOME_DIR"
  _rcf="$HOME_DIR/update.$$.rc"
  trap 'rm -f "$_rcf"; exit 130' INT TERM HUP
  rm -f "$_rcf"
  _zp=$(unzip -p "$1" module.prop 2>/dev/null | tr -d '\r')
  _new=$(printf '%s\n' "$_zp" | sed -n 's/^id=//p' | head -n 1)
  _name=$(printf '%s\n' "$_zp" | sed -n 's/^name=//p' | head -n 1)
  _pick="$D/pif_pick.sh"; _chk="$D/pif_check.sh"
  # The id in the zip is the id of another provider that is installed (Play Integrity Fork up to v19 uses PIF Inject's
  # id): the manager would put the new one in its place. Only when that was asked for.
  if [ -f "$ADB/modules/$_new/module.prop" ] && [ "$3" != replace ]; then
    _kz=$(pif_kind "$_zp"); _ki=$(pif_kind "$(tr -d '\r' < "$ADB/modules/$_new/module.prop")")
    if [ "$_kz" != "$_ki" ] && [ "$_kz" != other ] && [ "$_ki" != other ]; then
      _in=$(sed -n 's/^name=//p' "$ADB/modules/$_new/module.prop" | tr -d '\r' | head -n 1)
      echo "! ${_name:-This build} uses the module id of $_in ($_new): installing it would replace that one. Nothing was installed" >> "$PROG"
      [ "$1" = "$ZIP" ] && rm -f "$ZIP" "$ZIP.sha256"
      echo "UPD_DETAIL=$_in"; echo "UPD_RESULT=clash"; return 1
    fi
  fi
  echo "- Installing ${_name:-the Play Integrity provider} with ${m%% *}" >> "$PROG"
  keep_prev pif "${2:-$_new}"
  # How it is now, before the installer changes it:
  #   _pre     a module with that id is there already (an update, not a first install)
  #   _wasdis  switched off in the manager. The installer takes that marker off; it is put back, so an update never
  #            switches a provider on
  #   _paused  paused by hot swap
  #   _ld      loaded at this boot (its Zygisk part is in memory), from pif_check.sh
  _pre=0; [ -f "$ADB/modules/$_new/module.prop" ] && _pre=1
  _wasdis=0; [ -f "$ADB/modules/$_new/disable" ] && _wasdis=1
  _paused=0; [ -f "$_pick" ] && [ "$(sh "$_pick" ispaused "$_new")" = 1 ] && _paused=1
  _st=$(sh "$_chk" 2>/dev/null)
  _ld=$(printf '%s\n' "$_st" | sed -n "s/^PIF_MOD=$_new|.*|\([01]\)|[01]\$/\1/p" | head -n 1)
  # The other providers that are not marked for removal now. An installer may mark one: Play Integrity Fork does that to
  # the module id playintegrityfix, which is PIF Inject's too. Unless the new one is meant to take over (switch), such a
  # new marker is taken off again below: adding or updating one provider must not remove the other.
  # Not the old copy of this same provider under its former id: that one is meant to go (pif_swap).
  _safe=""
  for _i in $(printf '%s\n' "$_st" | sed -n 's/^PIF_MOD=\([^|]*\)|.*/\1/p'); do
    [ "$_i" = "$2" ] && pif_old "$2" "$_new" && continue
    [ "$_i" != "$_new" ] && [ -d "$ADB/modules/$_i" ] && [ ! -f "$ADB/modules/$_i/remove" ] && _safe="$_safe $_i"
  done
  { $m "$1" 2>&1; echo $? > "$_rcf"; } | tee "$LOG" >> "$PROG"
  rc=$(cat "$_rcf" 2>/dev/null); rm -f "$_rcf"; [ -n "$rc" ] || rc=1
  trap - INT TERM HUP
  [ "$1" = "$ZIP" ] && rm -f "$ZIP" "$ZIP.sha256"
  if [ "$rc" -eq 0 ]; then
    if [ "$3" != switch ]; then
      for _i in $_safe; do
        [ -f "$ADB/modules/$_i/remove" ] || continue
        rm -f "$ADB/modules/$_i/remove"
        echo "- Its installer marked $_i for removal: taken back, it stays installed" >> "$PROG"
      done
    fi
    if [ "$3" = off ] && [ -n "$_new" ] && [ "$_pre" = 0 ]; then
      # next to the running one: PIF Inject and Play Integrity Fork can be switched live (pif_pick.sh), so the new one
      # stays on but paused; any other pair: switched off with the manager's marker
      _run=$(sh "$_chk" 2>/dev/null | grep -v '^PIF_MOD=.*|1$' | sed -n -e 's/^PIF_MOD=\([^|]*\)|[^|]*|[^|]*|inject|1|.*/\1/p' -e 's/^PIF_MOD=\([^|]*\)|[^|]*|[^|]*|fork|1|.*/\1/p' | grep -vxF -- "$_new" | head -n 1)
      if [ -n "$_run" ] && [ -f "$_pick" ] && sh "$_pick" use "$_run" "$_run" "$_new" | grep -q "PICK_HOT=1"; then
        echo "- Installed paused: the provider that runs now stays as it is. It is loaded at the next reboot; from then on switching is live" >> "$PROG"
        echo "UPD_APPLY=hot"; echo "UPD_WHY=off"; echo "UPD_RESULT=ok"; return 0
      fi
      for _d in "$ADB/modules_update/$_new" "$ADB/modules/$_new"; do [ -d "$_d" ] && : > "$_d/disable"; done
      echo "- Installed switched off: the provider that runs now stays as it is" >> "$PROG"
      echo "UPD_APPLY=hot"; echo "UPD_WHY=off"; echo "UPD_RESULT=ok"; return 0
    fi
    if [ "$3" = switch ] && [ -n "$_new" ] && [ "$_pre" = 0 ]; then
      # it takes over at the next reboot: the new one on, every other provider switched off (the plain way)
      _all=$(sh "$_chk" 2>/dev/null | sed -n 's/^PIF_MOD=\([^|]*\)|.*/\1/p' | tr '\n' ' ')
      # shellcheck disable=SC2086
      [ -f "$_pick" ] && sh "$_pick" use "$_new" $_all >/dev/null
      echo "- It takes over at the next reboot; the provider that runs now is switched off then" >> "$PROG"
      echo "UPD_APPLY=reboot"; echo "UPD_WHY=switch"; echo "UPD_RESULT=ok"; return 0
    fi
    if [ "$_pre" = 0 ] && [ -z "$2" ]; then
      # a first install of this provider with nothing to step aside for: it starts at the next boot
      [ -f "$_pick" ] && sh "$_pick" sync
      echo "- Done: it starts at the next reboot" >> "$PROG"
      echo "UPD_APPLY=reboot"; echo "UPD_WHY=staged"; echo "UPD_RESULT=ok"; return 0
    fi
    # An update of a provider that is not loaded (switched off at boot, or installed since and still waiting): its
    # Zygisk code is not in memory, so the new files can go in place now; nothing to reboot for. It stays off or paused.
    if [ "$_ld" = 0 ] && { [ "$_wasdis" = 1 ] || [ "$_paused" = 1 ]; } && [ -d "$ADB/modules_update/$_new" ] && [ -d "$ADB/modules/$_new" ]; then
      if cp -af "$ADB/modules_update/$_new/." "$ADB/modules/$_new/" 2>/dev/null; then
        rm -rf "$ADB/modules_update/$_new"; rm -f "$ADB/modules/$_new/update"
        [ "$_wasdis" = 1 ] && : > "$ADB/modules/$_new/disable"
        [ -f "$_pick" ] && sh "$_pick" sync
        echo "- It is not running, so it was updated in place: nothing to reboot for" >> "$PROG"
        echo "UPD_APPLY=hot"; echo "UPD_WHY=off"; echo "UPD_RESULT=ok"; return 0
      fi
    fi
    pif_swap "$2" "$_new"
    _why=$(pif_live "${2:-$_new}" "$_new")
    if [ "$_wasdis" = 1 ]; then for _d in "$ADB/modules_update/$_new" "$ADB/modules/$_new"; do [ -d "$_d" ] && : > "$_d/disable"; done; fi
    [ -f "$_pick" ] && sh "$_pick" sync kick
    # in the place of another provider (the same module id): never live, it is another module
    [ "$3" = replace ] && [ -n "$_why" ] && _why=replace
    if [ -z "$_why" ]; then
      echo "- Done: live now, no reboot needed" >> "$PROG"
      echo "UPD_APPLY=hot"
    else
      case "$_why" in
        zygisk)  echo "- Its Zygisk code changed: that part starts at the next reboot" >> "$PROG" ;;
        id)      echo "- Its module id changed: the new one starts at the next reboot" >> "$PROG" ;;
        replace) echo "- It takes the place of the provider with the same module id at the next reboot" >> "$PROG" ;;
        *)       echo "- Done: it starts at the next reboot" >> "$PROG" ;;
      esac
      echo "UPD_APPLY=reboot"; echo "UPD_WHY=$_why"
    fi
    echo "UPD_RESULT=ok"
  else echo "! The installer failed (exit code $rc), see the lines above" >> "$PROG"; echo "UPD_RESULT=failed"; return 1; fi
}

# Apply a provider update without a reboot. Its Zygisk library is loaded into zygote at boot and stays there, so only
# a change of that code needs a reboot. Everything else is read from the module folder each time Play services starts
# (classes.dex, pif.prop / pif.json, the scripts), so when the zygisk/ folder is byte for byte the same, the manager's
# staged copy is put in place (as the manager would at boot), its pending-update marker cleared, and DroidGuard and the
# Play Store restarted (what osm0sis's killpi.sh does) to load it. A new module id is not loaded in zygote at all.
# $1 installed id, $2 new id. Prints nothing when applied live, else why not: id | staged | zygisk | copy.
pif_live() {
  _ln="$ADB/modules_update/$2"; _ll="$ADB/modules/$2"
  [ "$1" = "$2" ] || { echo id; return 0; }
  [ -d "$_ln" ] && [ -d "$_ll" ] || { echo staged; return 0; }
  same_zygisk "$_ll" "$_ln" || { echo zygisk; return 0; }
  cp -af "$_ln/." "$_ll/" 2>/dev/null || { echo copy; return 0; }
  rm -rf "$_ln"; rm -f "$_ll/update"
  echo "- Its Zygisk code is unchanged: applied live" >> "$PROG"
  # pif_check.sh compares with the versionCode seen at boot: this one is live now
  _snap="$ADB/omk_control/boot_modules.txt"
  if [ -f "$_snap" ]; then
    _vc=$(sed -n 's/^versionCode=//p' "$_ll/module.prop" 2>/dev/null | tr -d '\r' | head -n 1)
    case "$_vc" in *[!0-9]*) _vc="" ;; esac
    _stmp="$_snap.$$.tmp"
    while IFS= read -r _sl || [ -n "$_sl" ]; do
      case "$_sl" in
        "$2|"*) _rest=${_sl#*|}; printf '%s|%s|%s\n' "$2" "$_vc" "${_rest#*|}" ;;
        *) printf '%s\n' "$_sl" ;;
      esac
    done < "$_snap" > "$_stmp" && mv -f "$_stmp" "$_snap" || rm -f "$_stmp"
  fi
  for _p in com.google.android.gms.unstable com.android.vending; do killall "$_p" >/dev/null 2>&1 || pkill -f "$_p" >/dev/null 2>&1; done
  echo "- Restarted Play services (DroidGuard) and the Play Store" >> "$PROG"
  return 0
}
# Previous version, for "Revert": before an update replaces it, the installed module folder is copied (as it is, with
# its permissions) to $HOME_DIR/prev/<kind>/mod, with its id and version in prev/<kind>/info. One copy per kind.
keep_prev() {
  _src="$ADB/modules/$2"; _pd="$HOME_DIR/prev/$1"
  [ -n "$2" ] && [ -f "$_src/module.prop" ] || return 0
  rm -rf "$_pd.new"; mkdir -p "$_pd.new" || return 0
  if cp -af "$_src/." "$_pd.new/mod/" 2>/dev/null || { mkdir -p "$_pd.new/mod" && cp -af "$_src/." "$_pd.new/mod/" 2>/dev/null; }; then
    rm -f "$_pd.new/mod/update" "$_pd.new/mod/remove" "$_pd.new/mod/disable"
    _pv=$(sed -n 's/^version=//p' "$_src/module.prop" | tr -d '\r' | head -n 1)
    _pc=$(sed -n 's/^versionCode=//p' "$_src/module.prop" | tr -d '\r' | head -n 1)
    printf 'PREV_ID=%s\nPREV_VERSION=%s\nPREV_CODE=%s\nPREV_TIME=%s\n' "$2" "$_pv" "$_pc" "$(date +%s)" > "$_pd.new/info"
    rm -rf "$_pd"; mv "$_pd.new" "$_pd"
    echo "- Kept a copy of $_pv for Revert" >> "$PROG"
  else rm -rf "$_pd.new"; fi
  return 0
}
prev_info() {
  case "$1" in omk|pif) ;; *) return 1 ;; esac
  [ -f "$HOME_DIR/prev/$1/info" ] && [ -f "$HOME_DIR/prev/$1/mod/module.prop" ] && cat "$HOME_DIR/prev/$1/info"
  return 0
}
# Revert: the kept copy is staged the way the manager stages an install (modules_update/<id> and the module's update
# marker), the version it replaces is kept in its place (so Revert again undoes it), then it is applied live or at the
# next boot exactly like an update. $1 omk|pif, $2 the installed id.
revert() {
  case "$1" in omk|pif) ;; *) echo "UPD_RESULT=noprev"; return 1 ;; esac
  if [ -n "$2" ] && ! safe_id "$2"; then echo "UPD_RESULT=failed"; return 1; fi
  _pd="$HOME_DIR/prev/$1"
  # read, never sourced: the version text comes from a module.prop
  PREV_ID=$(sed -n 's/^PREV_ID=//p' "$_pd/info" 2>/dev/null | head -n 1)
  PREV_VERSION=$(sed -n 's/^PREV_VERSION=//p' "$_pd/info" 2>/dev/null | head -n 1)
  safe_id "$PREV_ID" || PREV_ID=""
  [ -n "$PREV_ID" ] && [ -f "$_pd/mod/module.prop" ] || { echo "UPD_RESULT=noprev"; return 1; }
  mkdir -p "$HOME_DIR"
  echo "- Reverting to $PREV_VERSION" > "$PROG"
  _st="$ADB/modules_update/$PREV_ID"
  rm -rf "$_st"; mkdir -p "$_st" && cp -af "$_pd/mod/." "$_st/" 2>/dev/null || { rm -rf "$_st"; echo "! Could not stage the kept copy" >> "$PROG"; echo "UPD_RESULT=failed"; return 1; }
  # settings files kept in a provider's folder (fingerprint and spoof settings) stay as they are now
  _cur="$ADB/modules/${2:-$PREV_ID}"
  for _f in custom.app_replace_list.txt custom.pif.json custom.pif.prop skipdelprop skipmatchdevice skippersistprop; do
    [ "$1" = pif ] && [ -f "$_cur/$_f" ] && cp -af "$_cur/$_f" "$_st/$_f"
  done
  [ -d "$ADB/modules/$PREV_ID" ] && : > "$ADB/modules/$PREV_ID/update"
  _hold="$PREV_ID"; _hver="$PREV_VERSION"
  keep_prev "$1" "${2:-$PREV_ID}"
  if [ "$1" = omk ]; then _why=$(omk_live)
  else pif_swap "${2:-$_hold}" "$_hold"; _why=$(pif_live "${2:-$_hold}" "$_hold"); [ -f "$D/pif_pick.sh" ] && sh "$D/pif_pick.sh" sync kick; fi
  echo "- Reverted to $_hver" >> "$PROG"
  if [ -z "$_why" ]; then echo "- Done: live now, no reboot needed" >> "$PROG"; echo "UPD_APPLY=hot"
  else echo "- It starts at the next reboot" >> "$PROG"; echo "UPD_APPLY=reboot"; echo "UPD_WHY=$_why"; fi
  echo "UPD_RESULT=ok"
}
# Same files with the same bytes in both zygisk/ folders (none in either counts as the same).
same_zygisk() {
  mkdir -p "$TMPD" 2>/dev/null && chmod 700 "$TMPD" 2>/dev/null
  _za="$TMPD/.pifz.a.$$"; _zb="$TMPD/.pifz.b.$$"
  (cd "$1/zygisk" 2>/dev/null && find . -type f | sort) > "$_za"
  (cd "$2/zygisk" 2>/dev/null && find . -type f | sort) > "$_zb"
  _r=0
  if cmp -s "$_za" "$_zb"; then
    while IFS= read -r _f; do cmp -s "$1/zygisk/$_f" "$2/zygisk/$_f" || { _r=1; break; }; done < "$_za"
  else _r=1; fi
  rm -f "$_za" "$_zb"
  return $_r
}

# A change of channel can change the module id (Play Integrity Fork v19 is playintegrityfix, newer builds are
# playintegrityfork). Newer builds remove the old id themselves; an older build does not know the new one, and both
# would then run. So when the installed id ($1) differs from the new one ($2): the old one is marked for removal at the
# next boot, and the settings files that osm0sis's own installer carries from the old id to the new one are carried back.
# pif_old: is the installed id ($1) such an old copy that the new id ($2) replaces?
pif_old() {
  case "$1" in playintegrityfix|playintegrityfork) ;; *) return 1 ;; esac
  [ -n "$2" ] && [ "$1" != "$2" ] && [ -d "$ADB/modules/$1" ] || return 1
  # only osm0sis's own build: PIF Inject (KOWX712) also uses the id playintegrityfix and is never removed here
  grep -qiE '^(name|author)=.*(osm0sis|fork)' "$ADB/modules/$1/module.prop" 2>/dev/null
}
pif_swap() {
  pif_old "$1" "$2" || return 0
  _dst="$ADB/modules_update/$2"; [ -d "$_dst" ] || _dst="$ADB/modules/$2"
  if [ -d "$_dst" ]; then
    for _f in custom.app_replace_list.txt custom.pif.json custom.pif.prop skipdelprop skipmatchdevice skippersistprop; do
      [ -f "$ADB/modules/$1/$_f" ] && [ ! -f "$_dst/$_f" ] && cp -af "$ADB/modules/$1/$_f" "$_dst/$_f" && echo "- Kept $_f" >> "$PROG"
    done
  fi
  : > "$ADB/modules/$1/remove" && echo "- $1 is removed at the next reboot (replaced by $2)" >> "$PROG"
  return 0
}

case "$1" in
  pif-fetch)   r=$(fetch "$2" "$3"); echo "$r"; dlog pif-update "fetch -> $r" ;;
  pif-revert)  r=$(revert pif "$2"); echo "$r"; dlog pif-update "revert -> $r" ;;
  pif-use)     shift; r=$(sh "$D/pif_pick.sh" use "$@"); echo "$r"; case "$r" in *PICK_RESULT=ok*) echo "UPD_RESULT=ok" ;; esac; dlog pif-update "use $* -> $r" ;;
  pif-keep)    r=$(sh "$D/pif_pick.sh" keep "$2"); echo "$r"; case "$r" in *PICK_RESULT=ok*) echo "UPD_RESULT=ok" ;; esac; dlog pif-update "keep $2 -> $r" ;;
  omk-revert)  r=$(revert omk oh_my_keymint); echo "$r"; dlog omk-update "revert -> $r" ;;
  prev)        prev_info "$2" ;;
  pif-install) r=$(install_zip "$2" "$3" "$4"); echo "$r"; dlog pif-update "install -> $r" ;;
  omk-fetch)   r=$(fetch "$2" "$3"); echo "$r"; dlog omk-update "fetch -> $r" ;;
  omk-install) r=$(install_zip "$2"); echo "$r"; dlog omk-update "install -> $r" ;;
  fetch)   r=$(fetch "$2" "$3"); echo "$r"; dlog update "fetch -> $r" ;;
  install) r=$(install_zip "$2"); echo "$r"; dlog update "install -> $r" ;;
  remove)  [ -d "$LIVE" ] && : > "$LIVE/remove" && echo "UPD_RESULT=ok" || echo "UPD_RESULT=failed" ;;
  keep)    rm -f "$LIVE/remove"; echo "UPD_RESULT=ok" ;;
  tools)   dl_tools ;;
  # A generic download helper: the same downloader chain and checksum tool. HTTPS only; output must not start with "-".
  dl)
    case "$2" in https://*) ;; *) echo "UPD_RESULT=badurl"; exit 1 ;; esac
    case "$2" in *[!A-Za-z0-9._/:+?%=\&-]*) echo "UPD_RESULT=badurl"; exit 1 ;; esac
    case "$3" in ''|-*) echo "UPD_RESULT=badurl"; exit 1 ;; esac
    if dl_get "$2" "$3"; then echo "UPD_RESULT=ok"; else echo "UPD_DETAIL=$DL_ERR"; echo "UPD_RESULT=nodownload"; fi ;;
  sha)     sha_of "$2" ;;
  *)       echo "usage: selfupdate.sh fetch <url> | install [zip] | remove | keep" ;;
esac
exit 0
