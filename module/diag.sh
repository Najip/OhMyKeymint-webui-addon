#!/system/bin/sh
# OMK diagnostics: why apps might get the phone's real attestation (unlocked bootloader, failing integrity) instead of
# Oh My Keymint's. Prints only what is safe to share and saves it to /sdcard/Download/omk_diag_<time>.txt as well.
# Never printed: the secret seeds in config.toml, keybox contents, the [device] identity values (serial, IMEI, ...).
#
# Run as root:   su -c sh /data/adb/modules/omk_control/diag.sh
#           or   su -c sh /sdcard/Download/omk_diag.sh

ADB="${OMK_TEST_ADB:-/data/adb}"
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
CFG="$CFGDIR/config.toml"
INJ="$CFGDIR/injector.toml"
HOME_DIR="$ADB/omk_control"
OUTDIR="${OMK_TEST_OUT:-/sdcard/Download}"
OUT="$OUTDIR/omk_diag_$(date +%Y%m%d_%H%M%S).txt"

if [ "$(id -u)" != 0 ] && [ -z "$OMK_TEST_ADB" ]; then echo "Run as root: su -c sh $0"; exit 1; fi

sec() { printf '\n===== %s =====\n' "$1"; }
prop() { sed -n "s/^$1=//p" "$2" 2>/dev/null | head -n 1; }
# a section of a TOML file, from its [header] to the line before the next one (sed only: no awk on some phones)
section() { sed -n "/^\\[$1\\]/,/^\\[/p" "$2" 2>/dev/null | sed '1!{/^\[/d}'; }
# A short fingerprint of a file. Some shells (su from Termux) have no sha256sum; try others, then cksum.
hash() {
  for c in sha256sum "toybox sha256sum" md5sum "toybox md5sum" "/data/adb/ksu/bin/busybox sha256sum" "/data/adb/ap/bin/busybox sha256sum" "/data/adb/magisk/busybox sha256sum"; do
    h=$($c "$1" 2>/dev/null | cut -d' ' -f1)
    [ -n "$h" ] && { echo "$h"; return; }
  done
  h=$(cksum < "$1" 2>/dev/null | cut -d' ' -f1); echo "${h:-?}"
}
# same content? (cmp, not the fingerprint: an empty fingerprint must never count as a match)
same() { [ -f "$1" ] && [ -f "$2" ] && cmp -s "$1" "$2"; }
# what a keybox holds, without its contents: keys, certificates, line endings
kbinfo() {
  echo "    keys: $(grep -c '<Key ' "$1" 2>/dev/null), certificates: $(grep -c '<Certificate' "$1" 2>/dev/null), PEM blocks: $(grep -c 'BEGIN CERTIFICATE' "$1" 2>/dev/null)$(grep -q "$(printf '\r')" "$1" && echo ', CRLF line endings')"
  grep -o 'algorithm="[^"]*"' "$1" 2>/dev/null | sort | uniq -c | sed 's/^/    /'
}

run() {
  sec "Phone"
  echo "date: $(date)"
  echo "model: $(getprop ro.product.manufacturer) $(getprop ro.product.model) ($(getprop ro.product.device))"
  echo "android: $(getprop ro.build.version.release) (SDK $(getprop ro.build.version.sdk)), patch $(getprop ro.build.version.security_patch)"
  if [ -d "$ADB/ksu" ]; then echo "manager: KernelSU ($(cat "$ADB/ksu/.version" 2>/dev/null))"
  elif [ -d "$ADB/ap" ]; then echo "manager: APatch"
  elif [ -d "$ADB/magisk" ]; then echo "manager: Magisk"; else echo "manager: ?"; fi

  sec "Boot state the system reports (Duck Detector also reads these)"
  for p in ro.boot.verifiedbootstate ro.boot.flash.locked ro.boot.vbmeta.device_state ro.boot.veritymode \
           ro.boot.warranty_bit ro.secureboot.lockstate ro.debuggable ro.build.type ro.build.tags; do
    echo "$p=$(getprop "$p")"
  done

  sec "Modules (keystore engines and companions)"
  for d in "$ADB"/modules/*/; do
    [ -f "$d/module.prop" ] || continue
    id=$(basename "$d"); name=$(prop name "$d/module.prop")
    case "$id $(printf '%s' "$name" | tr 'A-Z' 'a-z')" in
      *keymint*|*omk*|*tricky*|*teesim*|*tee*sim*|*keybox*|*integrity*|*rkp*|*zygisk*|*TA_utl*|*playintegrity*|*pif*) ;;
      *) continue ;;
    esac
    st=on; [ -f "$d/disable" ] && st=OFF; [ -f "$d/remove" ] && st=REMOVING
    echo "$id | $name | $(prop version "$d/module.prop") | $st"
  done
  [ -f "$ADB/modules/omk_control/tee_setup.sh" ] && sh "$ADB/modules/omk_control/tee_setup.sh" scan 2>/dev/null | grep -E '^TEE_(OTHER|KB)='

  sec "Oh My Keymint module"
  OM="$ADB/modules/oh_my_keymint"
  for k in id name version versionCode author updateJson; do echo "$k=$(prop "$k" "$OM/module.prop")"; done
  if [ -f "$OM/webroot/index.html" ] && [ ! -L "$OM/webroot" ]; then echo "webroot: its own WebUI (a fork?)"
  elif [ -L "$OM/webroot" ]; then echo "webroot: link -> $(readlink "$OM/webroot")"; else echo "webroot: none (as in the original)"; fi
  echo "files in /data/adb/omk:"; ls -la "$ADB/omk" 2>/dev/null | sed 's/^/  /'
  echo "files in $CFGDIR:"; ls -la "$CFGDIR" 2>/dev/null | sed 's/^/  /'
  echo "crash_count: $(cat "$CFGDIR/crash_count" 2>/dev/null | tr '\n' ' ')"
  # OMK writes its own log files (not to logcat): the newest ones in its logs folder
  echo "OMK log folder:"; ls -lt "$CFGDIR/logs" 2>/dev/null | head -n 8 | sed 's/^/  /'
  for f in $(ls -1t "$CFGDIR"/logs/* "$ADB"/omk/*.log "$CFGDIR"/*.log 2>/dev/null | head -n 2); do
    [ -f "$f" ] || continue
    echo "--- warnings and errors in $f (last 40)"
    grep -i -E 'warn|error|fail|revok|invalid|keybox|attest|reject|denied|panic' "$f" 2>/dev/null | grep -v -i -E 'seed|secret|nonce|private|privkey|imei|meid|serial|root_kek|hmac_key|master_key|BEGIN .* KEY|MII[A-Za-z0-9+/]{20}' | tail -n 40
    echo "--- last 40 lines of $f"
    tail -n 40 "$f" | grep -v -i -E 'seed|secret|nonce|private|privkey|imei|meid|serial|root_kek|hmac_key|master_key|BEGIN .* KEY|MII[A-Za-z0-9+/]{20}'
  done

  sec "Running OMK processes"
  ps -A -o PID,NAME,ARGS 2>/dev/null | grep -i -E 'omk|keymint|injector|keystore' | grep -v -E 'grep|diag.sh'
  [ -f "$ADB/modules/omk_control/omk_check.sh" ] && sh "$ADB/modules/omk_control/omk_check.sh" 2>/dev/null | grep -E '^OMK_(STATE|STATUS|REASON|VERSION|RUNNING|CONFIG|DISABLED)='

  sec "config.toml (version, section names, [trust] only)"
  if [ -f "$CFG" ]; then
    ls -la "$CFG"
    grep -n '^version' "$CFG"
    echo "sections: $(grep -o '^\[[^]]*\]' "$CFG" | tr '\n' ' ')"
    section trust "$CFG"
    # a quick sanity check: keymint does not start when config.toml cannot be parsed
    n=0
    while IFS= read -r l || [ -n "$l" ]; do
      n=$((n + 1)); inq=0; esc=0; _s=$l
      while [ -n "$_s" ]; do
        _c=${_s%"${_s#?}"}; _s=${_s#?}
        if [ $inq -eq 1 ]; then
          if [ $esc -eq 1 ]; then esc=0
          elif [ "$_c" = '\' ]; then esc=1
          elif [ "$_c" = '"' ]; then inq=0; fi
        else
          case "$_c" in '"') inq=1 ;; '#') break ;; esac
        fi
      done
      [ $inq -eq 1 ] && echo "  odd number of quotes on line $n"
    done < "$CFG"
    grep -q "$(printf '\r')" "$CFG" && echo "  Windows line endings (CR) found"
  else
    echo "MISSING: $CFG"
  fi

  sec "injector.toml (which apps OMK intercepts)"
  if [ -f "$INJ" ]; then ls -la "$INJ"; cat "$INJ"; else echo "MISSING: $INJ"; fi
  echo
  for p in com.eltavine.duckdetector com.google.android.gms com.android.vending io.github.vvb2060.keyattestation; do
    if grep -q "\"$p\"" "$INJ" 2>/dev/null; then echo "in scoop: $p"; else echo "NOT in scoop: $p"; fi
  done

  sec "Keyboxes (hash, size and shape only, never the contents)"
  for f in "$CFGDIR/keybox.xml" "$CFGDIR/keybox_strongbox.xml" "$ADB/omk/keybox.xml" "$ADB/omk/keybox_strongbox.xml"; do
    [ -f "$f" ] || continue
    echo "$f: $(wc -c < "$f") bytes, changed $(date -r "$f" '+%Y-%m-%d %H:%M' 2>/dev/null), sha256 $(hash "$f")"
    kbinfo "$f"
  done
  echo "keybox.xml backups (newest first; each holds the keybox that was REPLACED at that time; = same as the active one):"
  for b in $(ls -1t "$HOME_DIR/backup" 2>/dev/null | grep '^keybox\.xml\.' | head -n 8); do
    h=$(hash "$HOME_DIR/backup/$b"); m=" "; same "$HOME_DIR/backup/$b" "$CFGDIR/keybox.xml" && m="="
    echo "  $m $b  $(wc -c < "$HOME_DIR/backup/$b") bytes  $(printf "%.12s" "$h")"
  done
  echo "keybox library (WebUI):"
  for f in "$HOME_DIR"/keyboxes/*.xml "$HOME_DIR"/keyboxes_sb/*.xml; do
    [ -f "$f" ] || continue
    h=$(hash "$f"); m=" "; same "$f" "$CFGDIR/keybox.xml" && m="="
    echo "  $m ${f#"$HOME_DIR"/}  $(wc -c < "$f") bytes  $(printf "%.12s" "$h")"
  done

  sec "OMK addon state"
  echo "auto_target: $(cat "$HOME_DIR/auto_target" 2>/dev/null || echo unset)"
  echo "auto_skip.list:"; cat "$HOME_DIR/auto_skip.list" 2>/dev/null | sed 's/^/  /'
  echo "restart files waiting in $ADB/omk: $(ls "$ADB/omk" 2>/dev/null | grep '^restart\.' | tr '\n' ' ')"
  echo "newest backups:"; ls -1t "$HOME_DIR/backup" 2>/dev/null | head -n 6 | sed 's/^/  /'

  sec "Log (omk / keymint / injector / keystore errors, last 60 lines)"
  logcat -d 2>/dev/null | grep -i -E 'omk|keymint|injector|keystore|attest' | grep -v -i -E 'TaskSnapshot|seed|secret|nonce|private|privkey|imei|meid|serial|root_kek|hmac_key|master_key|BEGIN .* KEY|MII[A-Za-z0-9+/]{20}' | tail -n 80
}

mkdir -p "$OUTDIR" 2>/dev/null
run 2>&1 | tee "$OUT"
printf '\nSaved to %s\n' "$OUT"
