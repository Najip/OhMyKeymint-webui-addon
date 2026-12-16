#!/system/bin/sh
# Debug log of this WebUI (Settings > Debug log), in the spirit of RKP-Mfr-Auto-Match's.
# Usage: sh debuglog.sh on | off | status | snapshot | report | clear | log <tag> <message...>
#   on / off   the switch. While it is on, the helper scripts (link, keystore injector, self update, installer) note what
#              they did in /data/adb/omk_control/debug.log. Off by default.
#   snapshot   writes one block of diagnostics into the log: versions, device, root manager, OMK state, keystore engines,
#              link state, Play Integrity provider, and the names and sizes of OMK's files. Never file contents: no keybox,
#              no target list.
#   report     makes a snapshot, then prints the fields of the GitHub bug report form (VERSION= DEVICE= ROOT= OMK= TEE=
#              PIF=) and, after LOG_BEGIN, the end of the log.
#   clear      deletes the log.
#   log <tag> <message...>
#              adds one line when the switch is on (used by the helper scripts, and by the WebUI to note Play Integrity
#              provider switches under the PIF tag). Only ids, results and state - never accounts, emails, keys or config.
#   export <base64 text>
#              (developer options in the WebUI) makes a snapshot and writes one text file to the Download folder: the
#              WebUI's own part (timings, errors; passed in as base64), the whole debug log, the updater and installer
#              output, the module's file list, and what the phone still has from before the switch was on (filtered
#              logcat since boot, processes, auto-target log), so no reboot is needed. Prints EXPORT_FILE=<path>.
#              Never keybox, config or target contents.
ADB="${OMK_TEST_ADB:-/data/adb}"
HOME_DIR="$ADB/omk_control"
LOG="$HOME_DIR/debug.log"
FLAG="$HOME_DIR/debug_log"
MODS="$ADB/modules"
D="${0%/*}"; [ "$D" = "$0" ] && D=.
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"

stamp() { date '+%Y-%m-%d %H:%M:%S' 2>/dev/null; }
# Read one key from a module.prop with shell built-ins only (no sed/head/tr processes: this runs while the WebUI opens).
_CR=$(printf '\r')
prop() { { while IFS= read -r _l || [ -n "$_l" ]; do case "$_l" in "$1="*) _l=${_l#*=}; printf '%s\n' "${_l%"$_CR"}"; return 0 ;; esac; done < "$2"; } 2>/dev/null; return 0; }
gp() { command -v getprop >/dev/null 2>&1 && getprop "$1" 2>/dev/null; }
add() { mkdir -p "$HOME_DIR" 2>/dev/null; chmod 700 "$HOME_DIR" 2>/dev/null; printf '%s\n' "$*" >> "$LOG"; }
# keeps the log small: the newest 1500 lines once it grows past about 200 KB
trim() { [ -f "$LOG" ] || return 0; _sz=$(wc -c < "$LOG" 2>/dev/null | tr -d ' '); case "$_sz" in ''|*[!0-9]*) return 0 ;; esac; [ "$_sz" -gt 200000 ] && { tail -n 1500 "$LOG" > "$LOG.$$.tmp" && mv -f "$LOG.$$.tmp" "$LOG" || rm -f "$LOG.$$.tmp"; }; return 0; }

root_manager() {
  for k in "$ADB/ksud" "$ADB/ksu/bin/ksud"; do
    [ -x "$k" ] && { echo "KernelSU $("$k" --version 2>/dev/null | head -n 1 | sed 's/^ksud *//')"; return; }
  done
  for a in "$ADB/apd" "$ADB/ap/bin/apd"; do [ -x "$a" ] && { echo "APatch $("$a" --version 2>/dev/null | head -n 1)"; return; }; done
  command -v magisk >/dev/null 2>&1 && { echo "Magisk $(magisk -v 2>/dev/null | head -n 1)"; return; }
  echo unknown
}

device_line() { echo "$(gp ro.product.brand) $(gp ro.product.model), $(gp ro.build.display.id), Android $(gp ro.build.version.release) (SDK $(gp ro.build.version.sdk))"; }
tee_line() {
  out=""
  for l in $(sh "$D/tee_setup.sh" scan 2>/dev/null | sed -n 's/^TEE_OTHER=\([^|]*\)|\([^|]*\)|\([^|]*\)|\([01]\)$/\1:\4/p'); do out="$out $l"; done
  echo "other engines (id:enabled):${out:- none}"
}
pif_line() {
  sh "$D/pif_check.sh" 2>/dev/null | sed -n 's/^PIF_MOD=\([^|]*\)|\([^|]*\)|\([^|]*\)|[^|]*|\([01]\)|.*/\2 \3 (on=\4)/p' | tr '\n' ';'
}

snapshot() {
  add "=== snapshot $(stamp) ==="
  add "module: omk_control $(prop version "$MODS/omk_control/module.prop") (code $(prop versionCode "$MODS/omk_control/module.prop"))"
  add "device: $(device_line)"
  add "security patch: $(gp ro.build.version.security_patch), vendor $(gp ro.vendor.build.security_patch)"
  add "root: $(root_manager)"
  add "OMK: $(sh "$D/omk_check.sh" 2>/dev/null | grep -E '^(OMK_|MFR_)' | tr '\n' ' ')"
  add "$(tee_line)"
  add "link: $(sh "$D/link.sh" status 2>/dev/null | grep -E '^(LINK_|TA_)' | tr '\n' ' ')"
  add "play integrity: $(sh "$D/pif_check.sh" 2>/dev/null | grep -E '^(PIF_STATUS|PIF_ID|PIF_VARIANT|PIF_PICK|PIF_CONFLICT|PIF_PATCH|PIF_PATCH_SRC|PIF_MOD|ZYGISK_)' | tr '\n' ' ')"
  sb=$( (pm has-feature android.hardware.strongbox_keystore 2>/dev/null || cmd package has-feature android.hardware.strongbox_keystore 2>/dev/null) | head -n 1)
  add "strongbox feature: ${sb:-unknown}"
  add "omk files (names and sizes only):"
  [ -d "$CFGDIR" ] && ls -l "$CFGDIR" 2>/dev/null | sed 's/^/  /' >> "$LOG" || add "  (no $CFGDIR)"
  for f in update.log tee_setup.log; do
    [ -s "$HOME_DIR/$f" ] && { add "last of $f:"; tail -n 6 "$HOME_DIR/$f" | sed 's/^/  /' >> "$LOG"; }
  done
  add "=== end ==="
  trim
}

export_log() {
  dir="${OMK_TEST_DOWNLOAD:-/sdcard/Download}"
  mkdir -p "$dir" 2>/dev/null
  EXF="$dir/omk-webui-addon-log-$(date '+%Y%m%d-%H%M%S' 2>/dev/null).txt"
  snapshot
  {
    echo "=== OhMyKeymint-webui-addon log, $(stamp) ==="
    echo "module: $(prop version "$MODS/omk_control/module.prop") (code $(prop versionCode "$MODS/omk_control/module.prop")), device: $(device_line)"
    echo "root: $(root_manager)"
    echo ""
    [ -n "$1" ] && printf '%s' "$1" | base64 -d 2>/dev/null
    echo ""
    echo ""
    for n in debug.log update.log tee_setup.log; do
      echo "--- $n ---"
      if [ -s "$HOME_DIR/$n" ]; then cat "$HOME_DIR/$n"; else echo "(empty or missing)"; fi
      echo ""
    done
    # Things that were not written to the debug log because the switch was off until now (boot, earlier actions):
    # taken from what the phone still has, so no reboot is needed for a complete picture.
    echo "--- debug switch ---"
    if [ -f "$FLAG" ]; then echo "on since $(date -r "$FLAG" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo '?'); actions before that are not in debug.log, see logcat below"; else echo "off"; fi
    echo "boot completed: $(gp sys.boot_completed), uptime: $(cut -d' ' -f1 /proc/uptime 2>/dev/null)s"
    echo ""
    echo "--- downloaders (first one is tried first) ---"
    sh "$D/selfupdate.sh" tools 2>/dev/null | tr '\n' ' '; echo ""
    echo "app_process: $(ls -l /system/bin/app_process 2>/dev/null | sed 's/.* -> //'), dl.jar: $(ls -l "$D/bin/dl.jar" 2>/dev/null | awk '{print $5" bytes"}')"
    echo ""
    # Why the built-in downloader (dex) may fail here while it works from a terminal's su: the same download run several
    # ways from this shell (the one the WebUI uses), and what this shell has (user, groups, environment, DNS, network).
    echo "--- downloader test (from this WebUI's root shell) ---"
    _to=""; command -v timeout >/dev/null 2>&1 && _to="timeout 20"
    _tmp="$HOME_DIR/tmp"; mkdir -p "$_tmp" 2>/dev/null && chmod 700 "$HOME_DIR" "$_tmp" 2>/dev/null
    _url=https://github.com; _out="$_tmp/omk_dltest.$$.html"
    echo "id: $(id 2>&1)"
    echo "groups: $(grep -i '^groups' /proc/self/status 2>/dev/null | cut -f2-)"
    echo "env:"; env 2>/dev/null | grep -E '^(PATH|CLASSPATH|BOOTCLASSPATH|DEX2OATBOOTCLASSPATH|SYSTEMSERVERCLASSPATH|ANDROID_[A-Z_]*|LD_[A-Z_]*|ASH_STANDALONE|TMPDIR|HOME|SHELL|MAGISK[A-Z_]*|KSU[A-Z_]*|APATCH[A-Z_]*)=' | sed 's/^/  /'
    echo "dns: net.dns1=$(getprop net.dns1) net.dns2=$(getprop net.dns2) private_dns_mode=$(settings get global private_dns_mode 2>/dev/null)"
    echo "own cgroup: $(head -n 3 /proc/self/cgroup 2>/dev/null | tr '\n' ' ')"
    echo "ip rule (first lines):"; ip rule 2>/dev/null | head -n 12 | sed 's/^/  /'
    dtest() {  # name, then the command (the download goes to $_out)
      _n="$1"; shift; rm -f "$_out"
      _r=$($_to "$@" 2>&1); _c=$?
      echo "  $_n: exit $_c, $( [ -s "$_out" ] && echo "got $(wc -c < "$_out") bytes" || echo "no file"): $(printf '%s' "$_r" | tail -n 1 | cut -c1-160)"
    }
    if [ -f "$D/bin/dl.jar" ]; then
      dtest "dex as the updater runs it" env CLASSPATH="$D/bin/dl.jar" /system/bin/app_process /system/bin najip.dl.Main "$_url" "$_out"
      dtest "dex, clean environment" env -i PATH=/system/bin:/system/xbin ANDROID_ROOT=/system ANDROID_DATA=/data ANDROID_ART_ROOT="${ANDROID_ART_ROOT:-/apex/com.android.art}" ANDROID_I18N_ROOT="${ANDROID_I18N_ROOT:-/apex/com.android.i18n}" ANDROID_TZDATA_ROOT="${ANDROID_TZDATA_ROOT:-/apex/com.android.tzdata}" BOOTCLASSPATH="$BOOTCLASSPATH" CLASSPATH="$D/bin/dl.jar" /system/bin/app_process /system/bin najip.dl.Main "$_url" "$_out"
      dtest "dex, IPv4 only" env CLASSPATH="$D/bin/dl.jar" /system/bin/app_process -Djava.net.preferIPv4Stack=true /system/bin najip.dl.Main "$_url" "$_out"
      dtest "dex, from a new session (setsid)" setsid env CLASSPATH="$D/bin/dl.jar" /system/bin/app_process /system/bin najip.dl.Main "$_url" "$_out"
    else echo "  dex: no bin/dl.jar"; fi
    for _b in /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/magisk/busybox; do
      [ -x "$_b" ] || continue
      dtest "busybox wget" "$_b" wget -q -T 15 -O "$_out" "$_url"
      echo "  busybox nslookup: $($_to "$_b" nslookup github.com 2>&1 | grep -iE 'address|server|can.t' | tr '\n' ' ' | cut -c1-200)"
      break
    done
    echo "  ping (name lookup only): $($_to ping -c 1 -W 2 github.com 2>&1 | head -n 1 | cut -c1-120)"
    rm -f "$_out"
    echo ""
    echo "--- auto target ---"
    echo "monitor: $(sh "$D/autotarget.sh" status 2>/dev/null), switch: $(cat "$HOME_DIR/auto_target" 2>/dev/null || echo on)"
    [ -s "$HOME_DIR/auto_target.log" ] && echo "auto_target.log entries: $(wc -l < "$HOME_DIR/auto_target.log" 2>/dev/null | tr -d ' ')"
    echo ""
    echo "--- processes (keymint, omk, monitor) ---"
    ps -A -o PID,PPID,USER,NAME 2>/dev/null | grep -iE 'keymint|omk|inotifyd|autotarget' | grep -v grep
    echo ""
    echo "--- OMK folders (names and sizes only) ---"
    ls -la "$ADB/omk" 2>/dev/null || echo "(no $ADB/omk)"
    ls -la "$CFGDIR" 2>/dev/null || echo "(no $CFGDIR)"
    echo ""
    # OhMyKeymint's own on-disk logs: the newest lines of each file, sectioned (not a raw merge) so a glance shows which
    # file said what. Only the logs - never config.toml, injector.toml or keybox.xml (those hold targets and keys).
    echo "--- OhMyKeymint own logs ($CFGDIR/logs) ---"
    if [ -d "$CFGDIR/logs" ]; then
      _any=0
      for _lf in "$CFGDIR"/logs/*; do
        [ -f "$_lf" ] || continue
        _any=1
        echo "  [$(basename "$_lf")] $(wc -c < "$_lf" 2>/dev/null) bytes, newest 120 lines:"
        tail -n 120 "$_lf" 2>/dev/null | grep -v -i -E 'seed|secret|nonce|private|privkey|imei|meid|serial|root_kek|hmac_key|master_key|BEGIN .* KEY|MII[A-Za-z0-9+/]{20}' | sed 's/^/    /'
      done
      [ "$_any" = 0 ] && echo "  (logs folder is empty)"
    else
      echo "  (no $CFGDIR/logs)"
    fi
    echo "crash_count: $(cat "$CFGDIR/crash_count" 2>/dev/null || echo '(none)')"
    echo ""
    echo "--- logcat since boot, filtered (OMK, keystore, root manager, Zygisk, Play Integrity), last 400 lines ---"
    if [ -n "$OMK_TEST_LOGCAT" ]; then cat "$OMK_TEST_LOGCAT"; else logcat -d -b main,system,crash -v threadtime 2>/dev/null; fi \
      | grep -iE 'omk|ohmykeymint|keymint|keystore|ksud|kernelsu|apatch|magisk|zygisk|playintegrity|pif|omk_control' | grep -v -i -E 'seed|secret|nonce|private|privkey|imei|meid|serial|root_kek|hmac_key|master_key|BEGIN .* KEY|MII[A-Za-z0-9+/]{20}' | tail -n 400
    echo ""
    echo "--- state files ---"
    for n in install_state link_omk link_after_omk debug_log self_update.note; do [ -e "$HOME_DIR/$n" ] && echo "$n: $(cat "$HOME_DIR/$n" 2>/dev/null | head -n 3 | tr '\n' ' ')"; done
    echo ""
    echo "--- module folder ---"
    ls -la "$MODS/omk_control" 2>/dev/null
    ls -la "$ADB/modules_update/omk_control" 2>/dev/null && echo "(an update is staged)"
    echo "=== end ==="
  } > "$EXF" 2>/dev/null
  if [ -s "$EXF" ]; then
    chmod 0644 "$EXF" 2>/dev/null
    # let the gallery / file pickers see it right away
    am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://$EXF" >/dev/null 2>&1
    echo "EXPORT_FILE=$EXF"; echo "DBG_RESULT=ok"
  else
    rm -f "$EXF" 2>/dev/null; echo "DBG_RESULT=failed"
  fi
}

case "$1" in
  export)   export_log "$2" ;;
  on)       mkdir -p "$HOME_DIR"; : > "$FLAG"; add "$(stamp) debug log: on"; echo "DBG_RESULT=ok" ;;
  off)      add "$(stamp) debug log: off"; rm -f "$FLAG"; echo "DBG_RESULT=ok" ;;
  status)   echo "DBG_ON=$([ -f "$FLAG" ] && echo 1 || echo 0)"; echo "DBG_LINES=$( [ -f "$LOG" ] && wc -l < "$LOG" || echo 0)" ;;
  snapshot) snapshot; echo "DBG_RESULT=ok" ;;
  clear)    rm -f "$LOG"; echo "DBG_RESULT=ok" ;;
  log)      [ -f "$FLAG" ] && [ $# -ge 2 ] && { shift; t="$1"; shift; add "$(stamp) $t: $*"; trim; }; echo "DBG_RESULT=ok" ;;
  report)
    snapshot
    echo "VERSION=$(prop version "$MODS/omk_control/module.prop")"
    echo "DEVICE=$(device_line)"
    echo "ROOT=$(root_manager)"
    oc=$(sh "$D/omk_check.sh" 2>/dev/null)   # once for both fields
    echo "OMK=$(printf '%s\n' "$oc" | sed -n 's/^OMK_VERSION=//p' | head -n 1) ($(printf '%s\n' "$oc" | sed -n 's/^OMK_STATE=//p' | head -n 1))"
    echo "TEE=$(tee_line)"
    echo "PIF=$(pif_line)"
    echo "LOG_BEGIN"
    tail -n 80 "$LOG" 2>/dev/null ;;
  *)        echo "usage: debuglog.sh on | off | status | snapshot | report | clear | log <tag> <message>" ;;
esac
exit 0
