#!/system/bin/sh
# Keeps two keystore injectors from fighting each other (Tricky Store, TEESimulator, ... and OhMyKeymint).
# Used by the installer and by the WebUI ("Keystore injector" card on the Main tab).
# Usage: sh tee_setup.sh scan | disable [id...] | fetch | install | replace
#   scan      lists the other keystore injectors that are installed: TEE_OTHER=<id>|<name>|<version>|<enabled 1/0>
#             Tricky Addon (TA_utl) is not one, but it only works with Tricky Store: TEE_TA=1 says it is installed and
#             will be switched off together with an enabled Tricky Store.
#             Other keybox modules (a module whose id or name says "keybox", e.g. a keybox manager for Tricky Store) are
#             listed as TEE_KB=<id>|<name>|<version>|<enabled 1/0>: they are not injectors, but they hand keyboxes to
#             one. The WebUI's startup check (test builds) wants only the original OhMyKeymint active.
#   disable   switches the given injectors or keybox modules off (default: every enabled injector found by scan, never
#             a keybox module unless it is named). They are only DISABLED:
#             the module and its files stay, and you switch it on again in your module manager. Switching Tricky Store
#             off also switches Tricky Addon off (it has nothing to manage without Tricky Store).
#   fetch     downloads the latest release zip of the original OhMyKeymint (qwq233/OhMyKeymint, GitHub only) and checks
#             that it really is that module
#   install   runs the manager's own installer on the downloaded zip. Afterwards our WebUI is linked on OMK's card
#             (TEE_LINK=ok|pending|separate), unless you chose "separate" earlier
#   replace   fetch + install, and only when that worked, disable the other injectors. A failed download changes nothing,
#             so you are never left without any injector.
#   rkp       downloads the latest release of RKP-Mfr-Auto-Match (Najip/RKP-Mfr-Auto-Match, GitHub only), checks that it
#             really is that module and installs it. Nothing else is changed.
# Prints TEE_RESULT=ok|<reason>. Details of the installer run: /data/adb/omk_control/tee_setup.log
ADB="${OMK_TEST_ADB:-/data/adb}"
HOME_DIR="$ADB/omk_control"
TMPD="${OMK_TEST_TMP:-$HOME_DIR/tmp}"
D="${0%/*}"; [ "$D" = "$0" ] && D=.
safe_id() { case "$1" in ''|.|..|-*|*[!A-Za-z0-9._-]*) return 1 ;; esac; return 0; }
# $2 may be several lines (a script's answer): they are joined here, and only while the debug log is on
dlog() {
  [ -f "$HOME_DIR/debug_log" ] || return 0
  printf '%s %s: %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$1" "$(printf '%s' "$2" | tr '\n' ' ')" >> "$HOME_DIR/debug.log"
  _sz=$(wc -c < "$HOME_DIR/debug.log" 2>/dev/null | tr -d ' ')
  case "$_sz" in ''|*[!0-9]*) return 0 ;; esac
  [ "$_sz" -gt 200000 ] && { tail -n 1500 "$HOME_DIR/debug.log" > "$HOME_DIR/debug.log.$$.tmp" && mv -f "$HOME_DIR/debug.log.$$.tmp" "$HOME_DIR/debug.log" || rm -f "$HOME_DIR/debug.log.$$.tmp"; }
  return 0
}
MODS="$ADB/modules"
LINKSH="$MODS/omk_control/link.sh"
LOG="$HOME_DIR/tee_setup.log"
# What fetch/install work on: the original OhMyKeymint by default, RKP-Mfr-Auto-Match with "rkp". Each one is only ever
# downloaded from its own GitHub repository (latest release) and checked against its module.prop before it is installed.
ZIP="$TMPD/omk_original.zip"
API="https://api.github.com/repos/qwq233/OhMyKeymint/releases/latest"
BASE="https://github.com/qwq233/OhMyKeymint/releases/download/"
# The module's own update pointer: the single raw.githubusercontent.com JSON the root manager and the WebUI's
# "check updates" read. Preferred over the releases API because it needs no login (the unauthenticated API is empty
# or rate-limited on a phone) and names one canonical zip (releases carry one zip per ABI; a blind first-match can
# pick the wrong architecture). zipUrl is still validated against BASE before anything is downloaded.
UPDATE_JSON="https://raw.githubusercontent.com/qwq233/OhMyKeymint/changelog/update.json"
WHAT=omk
use_rkp() {
  WHAT=rkp
  ZIP="$TMPD/rkp_mfr_auto.zip"
  API="https://api.github.com/repos/Najip/RKP-Mfr-Auto-Match/releases/latest"
  BASE="https://github.com/Najip/RKP-Mfr-Auto-Match/releases/download/"
  UPDATE_JSON="https://raw.githubusercontent.com/Najip/RKP-Mfr-Auto-Match/main/update.json"
}

# Read one key from a module.prop with shell built-ins only (no sed/head/tr processes: this runs while the WebUI opens).
_CR=$(printf '\r')
prop() { { while IFS= read -r _l || [ -n "$_l" ]; do case "$_l" in "$1="*) _l=${_l#*=}; printf '%s\n' "${_l%"$_CR"}"; return 0 ;; esac; done < "$2"; } 2>/dev/null; return 0; }
# One line out, as printf '%s\n' would (printf is a separate program in Android's own shell, mksh; its print is not).
if [ -n "$KSH_VERSION" ]; then putl() { print -r -- "$1"; }; else putl() { printf '%s\n' "$1"; }; fi
# The same into $PV, without the $(...) subshell: scan looks at every installed module each time the WebUI opens.
propv() { PV=""; { while IFS= read -r _l || [ -n "$_l" ]; do case "$_l" in "$1="*) _l=${_l#*=}; PV=${_l%"$_CR"}; return 0 ;; esac; done < "$2"; } 2>/dev/null; return 0; }

# Which keystore injector a module directory is (same families as RKP-Mfr-Auto-Match), or nothing.
#   TrickyStore, TrickyStoreOSS and TEESimulatorRS share the id tricky_store; TEESimulator (JingMatrix) is teesim.
# Known ids are certain; for other ids a provider-specific file or an exact name is needed. There is deliberately no
# bare "*OSS*" match (HMA-OSS Zygisk and friends are not keystore modules). Never OhMyKeymint itself, this module or
# Tricky Addon.
# famv sets $FAM (no $(...) subshell: scan calls it for every installed module each time the WebUI opens); family
# prints it, for the few other callers. Its own variables start with _f, so the caller's d and id stay as they are.
famv() {  # dir id name
  FAM=""; _fd="$1"; _fid="$2"
  case "$_fid" in oh_my_keymint|omk_control|TA_utl) return 1 ;; esac
  # The name is compared in lower case below. Lower-casing starts a process (tr), and scan would do that for every
  # installed module, so first a look that needs none: every name the patterns below can match has "tricky", "tee" or
  # "keymint" in it (in any case), and the id tricky_store always goes on. Any other module skips the lower-casing.
  case "$_fid" in tricky_store) _fnm=$(printf '%s' "$3" | tr 'A-Z' 'a-z') ;; *)
    case "$3" in
      *[Tt][Rr][Ii][Cc][Kk][Yy]*|*[Tt][Ee][Ee]*|*[Kk][Ee][Yy][Mm][Ii][Nn][Tt]*) _fnm=$(printf '%s' "$3" | tr 'A-Z' 'a-z') ;;
      *) _fnm="" ;;
    esac ;;
  esac
  case "$_fid" in
    teesim) FAM=TEESimulator; return 0 ;;
    tricky_store)
      if [ -f "$_fd/libTrickyStoreOSS.so" ]; then FAM=TrickyStoreOSS
      elif [ -f "$_fd/libcertgen.so" ] || [ -f "$_fd/supervisor" ]; then FAM=TEESimulatorRS
      else
        case "$_fnm" in *"tricky"*"store"*"oss"*|*trickystore*oss*) FAM=TrickyStoreOSS ;;
          *"teesimulator"*"rs"*) FAM=TEESimulatorRS ;; *) FAM=TrickyStore ;; esac
      fi
      return 0 ;;
  esac
  [ -f "$_fd/libTrickyStoreOSS.so" ] && { FAM=TrickyStoreOSS; return 0; }
  if [ -f "$_fd/libcertgen.so" ] || [ -f "$_fd/supervisor" ]; then FAM=TEESimulatorRS; return 0; fi
  [ -f "$_fd/libTrickyStore.so" ] && { FAM=TrickyStore; return 0; }
  case "$_fnm" in
    *"tricky"*"store"*"oss"*|*trickystoreoss*) FAM=TrickyStoreOSS; return 0 ;;
    *"teesimulator"*"rs"*|*"teesimulator-rs"*) FAM=TEESimulatorRS; return 0 ;;
    *teesimulator*|*"tee simulator"*|*teesim*) FAM=TEESimulator; return 0 ;;
    *"tricky"*"store"*|*trickystore*) FAM=TrickyStore; return 0 ;;
    *"oh my keymint"*|*ohmykeymint*)   # an OhMyKeymint copy under another id, but not a WebUI / addon for it
      case "$_fnm" in *webui*|*addon*|*"web ui"*) return 1 ;; esac
      FAM=OhMyKeymint; return 0 ;;
  esac
  return 1
}
family() { famv "$@" && echo "$FAM"; }  # dir id name

# A keybox module that is not an injector: its id or name says "keybox". Never OhMyKeymint, this module, its companion
# RKP-Mfr-Auto-Match (it only reads OMK's keybox) or Tricky Addon (it goes with Tricky Store).
kbmod() {  # id name
  case "$1" in oh_my_keymint|omk_control|TA_utl|rkp_mfr_auto) return 1 ;; esac
  case "$1 $2" in *[Kk][Ee][Yy][Bb][Oo][Xx]*) return 0 ;; esac   # each letter in both cases: no tr for every module
  return 1
}

# Tricky Addon works with the tricky_store folder, so these families take it with them when they go off.
is_tricky() {  # family
  case "$1" in TrickyStore|TrickyStoreOSS|TEESimulatorRS) return 0 ;; esac
  return 1
}

TA="$MODS/TA_utl"
ta_here() { [ -f "$TA/module.prop" ] && [ ! -f "$TA/remove" ]; }

scan() {
  ta=0
  for d in "$MODS"/*/; do
    d="${d%/}"; [ -f "$d/module.prop" ] || continue
    [ -f "$d/remove" ] && continue
    id="${d##*/}"
    safe_id "$id" || continue
    propv name "$d/module.prop"; name=$(printf '%s' "$PV" | tr -d '|')
    en=1; [ -f "$d/disable" ] && en=0
    if ! famv "$d" "$id" "$name"; then
      kbmod "$id" "$name" && { propv version "$d/module.prop"; _v=$(printf '%s' "$PV" | tr -d '|'); putl "TEE_KB=$id|${name:-$id}|$_v|$en"; }
      continue
    fi
    fam=$FAM
    [ -n "$name" ] || name="$fam"
    propv version "$d/module.prop"; _v=$(printf '%s' "$PV" | tr -d '|')
    putl "TEE_OTHER=$id|$name|$_v|$en"
    [ "$en" = 1 ] && is_tricky "$fam" && ta=1
  done
  # Tricky Addon that goes off together with Tricky Store: installed, still on, and an enabled Tricky Store is there
  if [ "$ta" = 1 ] && ta_here && [ ! -f "$TA/disable" ]; then echo "TEE_TA=1"; else echo "TEE_TA=0"; fi
}

disable_ids() {
  ids="$*"
  found=$(scan)   # once for all of them: it looks at every installed module
  [ -n "$ids" ] || ids=$(printf '%s\n' "$found" | sed -n 's/^TEE_OTHER=\([^|]*\)|[^|]*|[^|]*|1$/\1/p')
  n=0; ta=0
  for id in $ids; do
    safe_id "$id" || continue
    # only what scan found; the id is never used as a path outside the modules directory
    printf '%s\n' "$found" | sed -n 's/^TEE_\(OTHER\|KB\)=\([^|]*\)|.*/\2/p' | grep -qxF -- "$id" || continue
    [ -d "$MODS/$id" ] || continue
    : > "$MODS/$id/disable" && n=$((n + 1))
    is_tricky "$(family "$MODS/$id" "$id" "$(prop name "$MODS/$id/module.prop")")" && ta=1
  done
  # Tricky Addon only works with Tricky Store: switched off with it, never removed
  if [ "$ta" = 1 ] && ta_here; then : > "$TA/disable"; echo "TEE_TA_DISABLED=1"; fi
  echo "TEE_DISABLED=$n"
}

manager() {
  if [ -n "$OMK_TEST_MANAGER" ]; then echo "$OMK_TEST_MANAGER"; return; fi
  for k in /data/adb/ksud /data/adb/ksu/bin/ksud; do [ -x "$k" ] && { echo "$k module install"; return; }; done
  for a in /data/adb/apd /data/adb/ap/bin/apd; do [ -x "$a" ] && { echo "$a module install"; return; }; done
  command -v magisk >/dev/null 2>&1 && echo "magisk --install-module"
}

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
download() { dl_get "$1" "$2"; }

is_original() {
  [ -f "$1" ] || return 1
  p=$(unzip -p "$1" module.prop 2>/dev/null | tr -d '\r') || return 1
  if [ "$WHAT" = rkp ]; then
    printf '%s\n' "$p" | grep -q '^id=rkp_mfr_auto$' || return 1
    printf '%s\n' "$p" | grep -q '^author=Najip$' || return 1
    printf '%s\n' "$p" | tr 'A-Z' 'a-z' | grep -q '^updatejson=https://raw.githubusercontent.com/najip/rkp-mfr-auto-match/'
    return
  fi
  printf '%s\n' "$p" | grep -q '^id=oh_my_keymint$' || return 1
  printf '%s\n' "$p" | grep -qE '^author=(James Clef|qwq233)$' || return 1
  printf '%s\n' "$p" | tr 'A-Z' 'a-z' | grep -q '^updatejson=https://raw.githubusercontent.com/qwq233/ohmykeymint/'
}

# Read zipUrl + version out of an update.json body ($1). Sets url and tag.
from_update_json() {
  url=$(printf '%s' "$1" | sed -n 's/.*"zipUrl"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
  tag=$(printf '%s' "$1" | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
}
# Read tag_name + the best .zip asset out of a GitHub releases body ($1). OMK ships a debug and a release build and,
# since 1.3.x, one zip per ABI: take a "-release-" asset first, the first zip otherwise. Sets url and tag.
from_releases_api() {
  tag=$(printf '%s' "$1" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
  _urls=$(printf '%s' "$1" | grep -o '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*\.zip"' | sed 's/.*:[[:space:]]*"//; s/"$//')
  url=$(printf '%s\n' "$_urls" | grep -i -- '-release-' | head -n 1); [ -n "$url" ] || url=$(printf '%s\n' "$_urls" | head -n 1)
}

sha_of() {
  for _s in sha256sum /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/magisk/busybox; do
    case "$_s" in sha256sum) command -v sha256sum >/dev/null 2>&1 || continue; _h=$(sha256sum "$1" 2>/dev/null) ;;
      *) [ -x "$_s" ] || continue; _h=$("$_s" sha256sum "$1" 2>/dev/null) ;; esac
    _h=${_h%% *}; [ ${#_h} -eq 64 ] && { echo "$_h"; return 0; }
  done
  return 1
}

fetch() {
  rm -f "$ZIP" "$ZIP.sha256"; mkdir -p "$HOME_DIR" "$TMPD" && chmod 700 "$HOME_DIR" "$TMPD" 2>/dev/null
  url=""; tag=""
  if [ -n "$OMK_TEST_API_FILE" ]; then
    from_releases_api "$(cat "$OMK_TEST_API_FILE" 2>/dev/null)"
  elif [ -n "$OMK_TEST_UPDATE_FILE" ]; then
    from_update_json "$(cat "$OMK_TEST_UPDATE_FILE" 2>/dev/null)"
  else
    [ -n "$(dl_tools)" ] || { echo "TEE_RESULT=nodownloader"; return 1; }
    # 1) the module's own update.json first: the same pointer the manager and the WebUI's "check updates" read.
    if [ -n "$UPDATE_JSON" ]; then
      j="$TMPD/omk_update.$$.json"; rm -f "$j"
      if dl_get "$UPDATE_JSON" "$j" application/json; then from_update_json "$(cat "$j" 2>/dev/null)"; fi
      rm -f "$j"
    fi
    # 2) fall back to the releases API only when update.json could not be read or carried no zipUrl.
    if [ -z "$url" ]; then
      t="$TMPD/omk_release.$$.json"; rm -f "$t"; dl_get "$API" "$t" application/vnd.github+json; rel=$(cat "$t" 2>/dev/null); rm -f "$t"
      [ -n "$rel" ] || { [ -n "$DL_ERR" ] && echo "TEE_DETAIL=$DL_ERR"; echo "TEE_RESULT=noapi"; return 1; }
      from_releases_api "$rel"
    fi
  fi
  [ -n "$url" ] || { echo "TEE_RESULT=noasset"; return 1; }
  case "$url" in "$BASE"*/*.zip) ;; *) echo "TEE_RESULT=badurl"; return 1 ;; esac
  case "$url" in *[!A-Za-z0-9._/:+%-]*) echo "TEE_RESULT=badurl"; return 1 ;; esac
  _url_l=$(printf '%s' "${url#https://}" | tr 'A-Z' 'a-z')
  case "$_url_l" in *//*|*../*|*/..|..|*/./*|*/.|*%2e*|*%2f*) echo "TEE_RESULT=badurl"; return 1 ;; esac
  if [ -n "$OMK_TEST_DL" ]; then cp -f "$OMK_TEST_DL" "$ZIP"; else download "$url" "$ZIP"; fi
  [ -s "$ZIP" ] || { rm -f "$ZIP"; [ -n "$DL_ERR" ] && echo "TEE_DETAIL=$DL_ERR"; echo "TEE_RESULT=nodownload"; return 1; }
  is_original "$ZIP" || { rm -f "$ZIP"; echo "TEE_RESULT=badzip"; return 1; }
  _got=$(sha_of "$ZIP" 2>/dev/null)
  [ -n "$_got" ] && ( umask 077; printf '%s\n' "$_got" > "$ZIP.sha256" )
  echo "TEE_TAG=$tag"; echo "TEE_URL=$url"; echo "TEE_RESULT=ok"
}

install_zip() {
  if [ -f "$ZIP.sha256" ]; then
    _exp=$(head -n 1 "$ZIP.sha256" 2>/dev/null)
    _got=$(sha_of "$ZIP" 2>/dev/null)
    if [ -n "$_exp" ] && [ -n "$_got" ] && [ "$_got" != "$_exp" ]; then
      rm -f "$ZIP" "$ZIP.sha256"; echo "TEE_RESULT=badzip"; return 1
    fi
  fi
  is_original "$ZIP" || { rm -f "$ZIP.sha256"; echo "TEE_RESULT=badzip"; return 1; }
  m=$(manager); [ -n "$m" ] || { echo "TEE_RESULT=nomanager"; return 1; }
  mkdir -p "$HOME_DIR" && chmod 700 "$HOME_DIR"
  $m "$ZIP" > "$LOG" 2>&1; rc=$?
  rm -f "$ZIP" "$ZIP.sha256"
  if [ $rc -eq 0 ]; then echo "TEE_RESULT=ok"; else echo "TEE_RESULT=failed"; return 1; fi
}

# After OMK was installed from here: our WebUI becomes the default on its card (same as the "linked" choice), unless
# you chose "separate" earlier. OMK itself is the unmodified release and keeps its own update link (qwq233 upstream);
# only the card's webroot link and its description line change, and both are put back on unlink or uninstall.
# If OMK's folder is not there yet (the manager finishes at reboot), link.sh sync does it at the next boot.
link_after() {
  [ -f "$LINKSH" ] || return 0
  if [ "$(cat "$HOME_DIR/link_omk" 2>/dev/null)" = 0 ]; then echo "TEE_LINK=separate"; return 0; fi
  if [ -d "$MODS/oh_my_keymint" ] && [ "$(sh "$LINKSH" on 2>/dev/null | sed -n 's/^LINK_RESULT=//p')" = ok ]; then
    echo "TEE_LINK=ok"; return 0
  fi
  mkdir -p "$HOME_DIR" && : > "$HOME_DIR/link_after_omk"
  echo "TEE_LINK=pending"
}

replace() {
  r=$(fetch) || { echo "$r"; return 1; }
  printf '%s\n' "$r" | grep '^TEE_TAG='
  r=$(install_zip) || { echo "$r"; return 1; }
  link_after
  disable_ids
  echo "TEE_RESULT=ok"
}

# Install RKP-Mfr-Auto-Match (the recommended pair): fetch + install, nothing else is touched.
rkp() {
  use_rkp
  r=$(fetch) || { echo "$r"; return 1; }
  printf '%s\n' "$r" | grep '^TEE_TAG='
  r=$(install_zip) || { echo "$r"; return 1; }
  echo "TEE_RESULT=ok"
}

case "$1" in
  scan)    scan; echo "TEE_RESULT=ok" ;;
  disable) shift; r=$(disable_ids "$@"); echo "$r"; dlog tee "disable $* -> $r"; echo "TEE_RESULT=ok" ;;
  fetch)   r=$(fetch); echo "$r"; dlog tee "fetch -> $r" ;;
  install) r=$(install_zip) && r="$r
$(link_after)"; echo "$r"; dlog tee "install -> $r" ;;
  replace) r=$(replace); echo "$r"; dlog tee "replace -> $r" ;;
  rkp)     r=$(rkp); echo "$r"; dlog tee "rkp -> $r" ;;
  *)       echo "usage: tee_setup.sh scan | disable [id...] | fetch | install | replace | rkp" ;;
esac
exit 0
