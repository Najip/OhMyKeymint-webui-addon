#!/system/bin/sh
# omk_strongbox_probe_v3.sh: read-only. Shows what each place Duck Detector cross-checks says about StrongBox.
# Changes nothing, restarts nothing, prints no keys. Safe to paste in a chat.
# Run as root:  su -c sh /sdcard/Download/omk_strongbox_probe_v3.sh
# The output is also saved to /sdcard/Download/strongbox_probe_<model>.txt
#
# Duck Detector (since 2026-11-28) compares four places and flags StrongBox when they disagree:
#   1. PackageManager feature android.hardware.strongbox_keystore   2. VINTF manifest (the vendor's HAL list)
#   3. ServiceManager: the StrongBox KeyMint service is registered   4. keystore2 getSecurityLevel(STRONGBOX)
# A phone without StrongBox passes only when all four say "none".
#
# v2: asks keystore2 directly (4), with the TEE level as a control; asks ServiceManager for the exact service names;
# reads the feature list from the system, not only the files; lists every module; saves the output to a file.
# v3: reads keystore2's answer right (v2 missed it because of a tab); prints the StrongBox feature file, VINTF
# fragments and init file in full (vendor config, no secrets), so a hide can keep everything else they declare;
# shows how modules are mounted.

MODEL=$(getprop ro.product.model 2>/dev/null | tr -c 'A-Za-z0-9._-' '_' | sed 's/_*$//')
OUT="/sdcard/Download/strongbox_probe_${MODEL:-phone}.txt"
[ -d /sdcard/Download ] && touch "$OUT" 2>/dev/null || OUT="/data/local/tmp/strongbox_probe_${MODEL:-phone}.txt"
[ -n "$PROBE_TEST_OUT" ] && OUT="$PROBE_TEST_OUT"
main() {
[ "$(id -u)" = 0 ] || echo "(not root: some answers will be missing; run with su -c)"
FEAT=android.hardware.strongbox_keystore
SB_SVC=android.hardware.security.keymint.IKeyMintDevice/strongbox
TEE_SVC=android.hardware.security.keymint.IKeyMintDevice/default
KS2=android.system.keystore2.IKeystoreService/default
yn() { if [ -n "$1" ]; then echo yes; else echo no; fi; }

echo "== Phone"
echo "  model=$(getprop ro.product.model) device=$(getprop ro.product.device) brand=$(getprop ro.product.brand)"
echo "  android=$(getprop ro.build.version.release) sdk=$(getprop ro.build.version.sdk) vendor_api=$(getprop ro.vendor.api_level) first_api=$(getprop ro.product.first_api_level)"
echo "  rom=$(getprop ro.build.display.id)  soc=$(getprop ro.soc.model) $(getprop ro.board.platform)"
echo "  props mentioning strongbox:"
getprop 2>/dev/null | grep -i strongbox | sed 's/^/    /'
getprop 2>/dev/null | grep -i -q strongbox || echo "    none"

echo
echo "== 1. PackageManager feature ($FEAT)"
PMLIST=$(pm list features 2>/dev/null)
if [ -n "$PMLIST" ]; then
  PM=$(printf '%s\n' "$PMLIST" | grep -i "feature:$FEAT")
  echo "  system feature list: $(yn "$PM")${PM:+ ($PM)}"
  echo "  related keystore features:"
  printf '%s\n' "$PMLIST" | grep -i -E 'keystore|strongbox|identity_credential|security' | sed 's/^/    /'
else
  PM=""; echo "  (pm list features gave no answer)"
fi
echo "  files that declare it:"
FF=""
for d in /system/etc/permissions /system/etc/sysconfig /system_ext/etc/permissions /vendor/etc/permissions /vendor/etc/sysconfig \
         /odm/etc/permissions /product/etc/permissions /product/etc/sysconfig /apex/*/etc/permissions; do
  for f in "$d"/*.xml; do
    [ -f "$f" ] || continue
    if grep -q "$FEAT" "$f" 2>/dev/null; then
      echo "    $f"; grep -n "$FEAT" "$f" | sed 's/^/        /' | head -n 3; FF="$FF $f"
    fi
  done
done
[ -n "$FF" ] || echo "    none"

echo
echo "== 2. VINTF manifests that mention StrongBox"
VF=""
for d in /vendor/etc/vintf /odm/etc/vintf /system/etc/vintf /system_ext/etc/vintf /product/etc/vintf /apex/*/etc/vintf; do
  for f in "$d"/manifest.xml "$d"/manifest_*.xml "$d"/manifest/*.xml; do
    [ -f "$f" ] || continue
    if grep -q -i strongbox "$f" 2>/dev/null; then
      echo "    $f"; VF="$VF $f"
      grep -n -i -B4 -A2 strongbox "$f" 2>/dev/null | grep -i -E "<name>|<instance>|<fqname>|<version>|strongbox" | sed 's/^/        /' | head -n 10
    fi
  done
done
[ -n "$VF" ] || echo "    none"

echo
echo "== 3. ServiceManager"
SBC=$(service check "$SB_SVC" 2>/dev/null)
TEC=$(service check "$TEE_SVC" 2>/dev/null)
echo "  $SB_SVC: ${SBC:-(no answer)}"
echo "  $TEE_SVC: ${TEC:-(no answer)}"
SL=$(service list 2>/dev/null | grep -i -E 'keymint|keymaster|strongbox|keystore|android.security.compat|remotelyprovisioned')
echo "  registered keystore-related services:"
if [ -n "$SL" ]; then printf '%s\n' "$SL" | sed 's/^/    /'; else echo "    (service list unavailable)"; fi
case "$SBC" in *"not found"*) SBREG="" ;; *found*) SBREG=yes ;; *) SBREG=$(printf '%s\n' "$SL" | grep -i "IKeyMintDevice/strongbox") ;; esac
SMREAD=yes; [ -z "$SBC" ] && [ -z "$SL" ] && SMREAD=""

echo
echo "== 4. keystore2 getSecurityLevel (the root shell's own answer: OMK, TEESimulator and Tricky Store only change"
echo "      it for the apps they target, so this is the phone's real answer)"
# IKeystoreService transaction 1 = getSecurityLevel(SecurityLevel); 1 = TRUSTED_ENVIRONMENT, 2 = STRONGBOX.
# A returned interface is a binder object (type word 73682a85); "hardware unavailable" is a service-specific
# exception (fffffff8) with code -68 (ffffffbc), what a phone without StrongBox answers.
ks2() {
  r=$(service call "$KS2" 1 i32 "$1" 2>&1 | tr '\n' ' ')
  # only the data words: drop "Result: Parcel(", the 0x... offsets, the quoted text column and the closing ")"
  w=$(printf '%s' "$r" | sed "s/Result: Parcel(//; s/'[^']*'//g; s/0x[0-9a-fA-F]*://g; s/)//g" | tr '\t' ' ' | tr -s ' ' | sed 's/^ //')
  first=${w%% *}
  case "$first" in
    00000000) case "$w" in *73682a85*|*73622a85*|*77682a85*) echo interface ;; *) echo "no interface ($w)" ;; esac ;;
    fffffff8) case "$w" in *ffffffbc*) echo "unavailable (-68)" ;; *) echo "error ($w)" ;; esac ;;
    "") echo "no answer: $(printf '%s' "$r" | cut -c1-100)" ;;
    *) echo "other ($(printf '%s' "$w" | cut -c1-100))" ;;
  esac
}
KT=$(ks2 1); KS=$(ks2 2)
echo "  TEE (control):  $KT"
echo "  StrongBox:      $KS"
case "$KT" in interface) KOK=yes ;; *) KOK=""; echo "  (the control did not return an interface: this method does not work here, read Duck's line instead)" ;; esac

echo
echo "== 5. HAL processes and the init services that start them"
PS=$(ps -A -o PID,USER,NAME 2>/dev/null | grep -i -E 'keymint|keymaster|strongbox|weaver|secure_element|gatekeeper' | grep -v grep)
if [ -n "$PS" ]; then printf '%s\n' "$PS" | sed 's/^/    /'; else echo "    none visible"; fi
getprop 2>/dev/null | grep -i 'init.svc' | grep -i -E 'keymint|keymaster|strongbox|weaver|secure_element' | sed 's/^/    /'
echo "  rc files that mention strongbox:"
RC=""
for f in /vendor/etc/init/*.rc /odm/etc/init/*.rc /system/etc/init/*.rc /system_ext/etc/init/*.rc /product/etc/init/*.rc; do
  [ -f "$f" ] || continue
  if grep -q -i strongbox "$f" 2>/dev/null; then
    echo "    $f"; grep -n -i -E "^service |strongbox" "$f" | sed 's/^/        /' | head -n 4; RC="$RC $f"
  fi
done
[ -n "$RC" ] || echo "    none"

echo
echo "== 6. Root, modules and overlays"
echo "  root: $(ls -d /data/adb/ksu /data/adb/ap /data/adb/magisk 2>/dev/null | tr '\n' ' ')$(ksud -V 2>/dev/null | head -n 1)"
for m in /data/adb/modules/*/; do
  [ -f "${m}module.prop" ] || continue
  id=$(sed -n 's/^id=//p' "${m}module.prop" | head -n 1)
  ver=$(sed -n 's/^version=//p' "${m}module.prop" | head -n 1)
  au=$(sed -n 's/^author=//p' "${m}module.prop" | head -n 1)
  st=on; [ -e "${m}disable" ] && st=off; [ -e "${m}remove" ] && st=removing
  echo "    $id $ver by $au ($st)"
done
CFG=/data/misc/keystore/omk/config.toml
if [ -r "$CFG" ]; then
  m=$(grep -E '^[[:space:]]*mask_strongbox_feature' "$CFG" 2>/dev/null | head -n 1)
  echo "  OMK StrongBox mask (fork setting): ${m:-not set}"
fi
echo "  module files that touch vendor/etc/permissions or vintf:"
MF=$(ls -d /data/adb/modules/*/system/vendor/etc/permissions /data/adb/modules/*/vendor/etc/permissions \
           /data/adb/modules/*/system/vendor/etc/vintf /data/adb/modules/*/vendor/etc/vintf 2>/dev/null)
if [ -n "$MF" ]; then printf '%s\n' "$MF" | sed 's/^/    /'; else echo "    none"; fi

echo
echo "== 7. The StrongBox files in full (vendor config, no keys)"
for f in $FF $VF $RC; do
  echo "  ---- $f ($(stat -c '%s bytes, %U:%G %a' "$f" 2>/dev/null), label $(ls -Z "$f" 2>/dev/null | cut -d' ' -f1))"
  sed 's/^/  | /' "$f" 2>/dev/null
done
[ -n "$FF$VF$RC" ] || echo "  none"
echo "  mount method: metamodule=$(readlink /data/adb/metamodule 2>/dev/null || echo none), $(mount 2>/dev/null | grep -c -E ' /vendor/etc' ) mounts on /vendor/etc"
mount 2>/dev/null | grep -E ' /vendor/etc' | head -n 5 | sed 's/^/    /'

echo
echo "== Summary (what Duck compares)"
pm=no; [ -n "$PM" ] && pm=yes; [ -z "$PMLIST" ] && { pm=no; [ -n "$FF" ] && pm="yes (files)"; }
sm=$(yn "$SBREG"); [ -n "$SMREAD" ] || sm=unknown
ks=unknown; [ -n "$KOK" ] && case "$KS" in interface) ks=yes ;; unavailable*|"no interface"*) ks=no ;; esac
echo "  1. PackageManager feature   : $pm"
echo "  2. VINTF declares StrongBox : $(yn "$VF")"
echo "  3. ServiceManager has it    : $sm"
echo "  4. keystore2 gives a level  : $ks"
y=0; n=0; u=0
for a in "$pm" "$(yn "$VF")" "$sm" "$ks"; do case "$a" in yes*) y=$((y + 1)) ;; no) n=$((n + 1)) ;; *) u=$((u + 1)) ;; esac; done
if [ $u -gt 0 ]; then echo "  -> $u of 4 could not be read: partial verdict ($y yes, $n no)"; fi
if [ $y = 0 ] && [ $n -gt 0 ]; then echo "  -> all readable places say NO: looks like a phone without StrongBox"
elif [ $n = 0 ] && [ $y -gt 0 ]; then echo "  -> all readable places say YES: real StrongBox, consistent"
elif [ $y -gt 0 ] && [ $n -gt 0 ]; then echo "  -> they DISAGREE: this is what Duck flags"; fi
echo "Done. Nothing was changed."
}
main 2>&1 | tee "$OUT"
echo "Saved: $OUT"
exit 0
