#!/bin/sh
# Fixture tests for module/omk_check.sh
set -e
cd "$(dirname "$0")/.."
CHECK="module/omk_check.sh"
fail=0
mk() { # name author updateJson [extra-dir-file]
  T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg"
  mkdir -p "$T/adb/modules" "$T/adb/modules_update"
}
put() { # dir author updateJson
  mkdir -p "$1"; { echo "id=oh_my_keymint"; echo "name=OhMyKeymint"; echo "version=v1.2.3"; echo "author=$2"; [ -n "$3" ] && echo "updateJson=$3"; true; } > "$1/module.prop"
}
expect() { # label state source
  out=$(sh "$CHECK"); st=$(echo "$out" | sed -n 's/^OMK_STATE=//p'); so=$(echo "$out" | sed -n 's/^OMK_SOURCE=//p')
  if [ "$st" = "$2" ] && [ "$so" = "$3" ]; then echo "ok   $1 -> $st/$so"; else echo "FAIL $1: got $st/$so, wanted $2/$3"; fail=1; fi
}
OFF="https://raw.githubusercontent.com/qwq233/OhMyKeymint/changelog/update.json"
FORK="https://raw.githubusercontent.com/ITxiao6666/OhMyKeymint/changelog/update.json"

mk; expect "not installed" missing ""
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" "$OFF"; expect "official, active" ok live
mk; put "$T/adb/modules_update/oh_my_keymint" "James Clef" "$OFF"; mkdir -p "$T/adb/modules/oh_my_keymint"; touch "$T/adb/modules/oh_my_keymint/update"; expect "official, just installed (before reboot)" ok pending
mk; put "$T/adb/modules/oh_my_keymint" "James Clef,ITxiao6666" "$FORK"; expect "fork" fork live
mk; put "$T/adb/modules_update/oh_my_keymint" "James Clef,ITxiao6666" "$FORK"; expect "fork, just installed" fork pending
mk; put "$T/adb/modules/oh_my_keymint" "Someone" "$OFF"; expect "official link but other author" fork live
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" "$FORK"; expect "official author but fork link" fork live
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" ""; expect "no update link" unverified live
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" "https://RAW.githubusercontent.com/qwq233/OhMyKeymint/main/update.json"; expect "official link, different case/branch" ok live
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" "$OFF"; touch "$T/adb/modules/oh_my_keymint/remove"; expect "scheduled for removal" missing ""
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" "$OFF"; touch "$T/adb/modules/oh_my_keymint/disable"
out=$(sh "$CHECK"); echo "$out" | grep -q '^OMK_DISABLED=1$' && echo "ok   disabled flag" || { echo "FAIL disabled flag"; fail=1; }

# ----- status model (what the WebUI and the installer show)
field() { sh "$CHECK" | sed -n "s/^$1=//p"; }
expect_status() { # label status reason
  st=$(field OMK_STATUS); re=$(field OMK_REASON)
  if [ "$st" = "$2" ] && [ "$re" = "$3" ]; then echo "ok   status: $1 -> $st${re:+/$re}"; else echo "FAIL status $1: got $st/$re, wanted $2/$3"; fail=1; fi
}
live() { put "$T/adb/modules/oh_my_keymint" "James Clef" "$OFF"; }
running() { mkdir -p "$T/adb/omk"; echo $$ > "$T/adb/omk/keymint-daemon.pid"; }
withcfg() { mkdir -p "$T/cfg"; : > "$T/cfg/config.toml"; }
mk; expect_status "no OMK" missing ""
mk; live; running; withcfg; expect_status "running with config" active ""
mk; live; withcfg; expect_status "installed, daemon stopped" inactive stopped
mk; live; running; withcfg; touch "$T/adb/modules/oh_my_keymint/disable"; expect_status "disabled in the manager" inactive disabled
mk; live; running; expect_status "running but config.toml unreadable" error noconfig
mk; put "$T/adb/modules_update/oh_my_keymint" "James Clef" "$OFF"; expect_status "just installed" restart ""
mk; put "$T/adb/modules/oh_my_keymint" "x,y" "$FORK"; expect_status "fork: a variant, not an error" inactive stopped
mk; put "$T/adb/modules/oh_my_keymint" "James Clef" ""; expect_status "no update link: not an error either" inactive stopped

# ----- recommended pair
mfr_expect() { m=$(field MFR_STATE); v=$(field MFR_VERSION); if [ "$m" = "$2" ] && [ "$v" = "$3" ]; then echo "ok   mfr: $1 -> $m $v"; else echo "FAIL mfr $1: got $m $v, wanted $2 $3"; fail=1; fi; }
mk; mfr_expect "not installed" missing ""
rkp() { mk; RKPD="$T/adb/modules/rkp_mfr_auto"; mkdir -p "$RKPD"; printf 'version=v0.4.0\nupdateJson=%s\n' "${1:-https://raw.githubusercontent.com/Najip/RKP-Mfr-Auto-Match/main/update.json}" > "$RKPD/module.prop"; : > "$RKPD/post-fs-data.sh"; echo "Zygisk (ReZygisk): mfr=Google" > "$RKPD/last.log"; }
MARK=$(mktemp -u); export OMK_TEST_BTIME=1 OMK_TEST_RKP_MARK="$MARK"   # no boot marker unless a test makes one
rkp; mfr_expect "installed, ran this boot" installed v0.4.0
rkp; touch "$RKPD/disable"; mfr_expect "switched off in the manager" disabled v0.4.0
mkdir -p "$T/adb/modules_update/rkp_mfr_auto"; echo "version=v0.5.0" > "$T/adb/modules_update/rkp_mfr_auto/module.prop"; mfr_expect "just installed" pending v0.5.0
rkp; touch "$RKPD/remove"; mfr_expect "scheduled for removal" missing ""
err_expect() { m=$(field MFR_STATE); e=$(field MFR_ERROR); if [ "$m" = error ] && [ "$e" = "$2" ]; then echo "ok   mfr error: $1 -> $e"; else echo "FAIL mfr error $1: got $m/$e, wanted error/$2"; fail=1; fi; }
rkp "https://example.com/u.json"; err_expect "another update source" fork
rkp; rm -f "$RKPD/post-fs-data.sh"; err_expect "boot script missing" files
rkp; rm -f "$RKPD/last.log"; err_expect "never ran" notrun
rkp; OMK_TEST_BTIME=$(( $(date +%s) + 100 )); export OMK_TEST_BTIME; err_expect "log older than the boot" notrun; OMK_TEST_BTIME=1
# the clock was not set yet when the boot script ran: the log looks older than the boot although it is from this boot
OMK_TEST_BTIME=$(( $(date +%s) + 100 )); export OMK_TEST_BTIME
rkp; : > "$MARK"; mfr_expect "log older than the boot, but the boot marker is there: it ran" installed v0.4.0
rkp; rm -f "$RKPD/last.log"; mfr_expect "no log at all, but the boot marker is there: it ran" installed v0.4.0
rkp; echo "Zygisk backend missing; install ReZygisk" > "$RKPD/last.log"; err_expect "marker there, no Zygisk: still said" zygisk
rm -f "$MARK"
rkp; touch -d @86400 "$RKPD/last.log"; mfr_expect "no marker, log time from an unset clock: no false alarm" installed v0.4.0
rkp; touch -d @1700000000 "$RKPD/last.log"; err_expect "no marker, log from an earlier boot: did not run" notrun
OMK_TEST_BTIME=1; export OMK_TEST_BTIME
rkp; echo "Zygisk backend missing; install ReZygisk" > "$RKPD/last.log"; err_expect "no Zygisk" zygisk
rkp; touch "$RKPD/disable"; rm -f "$RKPD/last.log"; mfr_expect "switched off is never an error" disabled v0.4.0
# --- StrongBox hide companion (sbhide_ks2) ---
sbh_expect() { m=$(field SBHIDE_STATE); v=$(field SBHIDE_VERSION); if [ "$m" = "$2" ] && [ "$v" = "$3" ]; then echo "ok   sbhide: $1 -> $m $v"; else echo "FAIL sbhide $1: got $m $v, wanted $2 $3"; fail=1; fi; }
mk; sbh_expect "not installed" missing ""
sbh() { mk; SBHD="$T/adb/modules/sbhide_ks2"; mkdir -p "$SBHD"; printf 'version=v0.1.0\nupdateJson=%s\n' "${1:-https://raw.githubusercontent.com/Najip/StrongBox-Hider/main/update.json}" > "$SBHD/module.prop"; }
sbh; sbh_expect "installed" installed v0.1.0
sbh; touch "$SBHD/disable"; sbh_expect "switched off" disabled v0.1.0
sbh; touch "$SBHD/remove"; sbh_expect "scheduled for removal" missing ""
sbh; mkdir -p "$T/adb/modules_update/sbhide_ks2"; echo "version=v0.2.0" > "$T/adb/modules_update/sbhide_ks2/module.prop"; sbh_expect "just installed" pending v0.2.0
sbh "https://example.com/u.json"; m=$(field SBHIDE_STATE); e=$(field SBHIDE_ERROR); if [ "$m" = error ] && [ "$e" = fork ]; then echo "ok   sbhide error: another update source -> fork"; else echo "FAIL sbhide fork: got $m/$e"; fail=1; fi

exit $fail
