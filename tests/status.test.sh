#!/bin/sh
# Fixture tests for module/status.sh (the line shown in the module manager)
cd "$(dirname "$0")/.."
fail=0
OFF="https://raw.githubusercontent.com/qwq233/OhMyKeymint/changelog/update.json"
setup() {
  T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg"
  mkdir -p "$T/adb/modules/omk_control" "$T/adb/modules" "$T/adb/omk_control" "$T/cfg"
  printf 'id=omk_control\nname=OMK Control\nversion=v1\ndescription=Control panel for Oh My Keymint.\n' > "$T/adb/modules/omk_control/module.prop"
  cp module/omk_check.sh module/status.sh "$T/adb/modules/omk_control/"
}
omk() { mkdir -p "$T/adb/modules/oh_my_keymint"; printf 'id=oh_my_keymint\nversion=v1.2.3\nauthor=James Clef\nupdateJson=%s\n' "$OFF" > "$T/adb/modules/oh_my_keymint/module.prop"; }
run() { sh "$T/adb/modules/omk_control/status.sh"; }
desc() { sed -n 's/^description=//p' "$T/adb/modules/omk_control/module.prop"; }
check() { # label pattern
  d=$(desc)
  case "$d" in *"$2"*) echo "ok   $1";; *) echo "FAIL $1: $d"; fail=1;; esac
}
setup; run; check "no OMK" "[🔍 No OMK found"; check "keeps base text" "Control panel for Oh My Keymint."
setup; omk; : > "$T/cfg/config.toml"; echo $$ > /dev/null; mkdir -p "$T/adb/omk"; echo $$ > "$T/adb/omk/keymint-daemon.pid"; run; check "active" "[✅ Active · OMK v1.2.3"
check "mfr missing" "🟡 RKP-Mfr-Auto-Match not installed"
mkdir -p "$T/adb/modules/rkp_mfr_auto"; echo "version=v0.4.0" > "$T/adb/modules/rkp_mfr_auto/module.prop"; run; check "mfr installed" "🟢 RKP-Mfr-Auto-Match]"
run; run; n=$(desc | grep -o '^\[' | wc -l); [ "$n" = "1" ] && echo "ok   idempotent (one prefix)" || { echo "FAIL idempotent: $(desc)"; fail=1; }
echo "⬆️ OMK v1.3.0 available" > "$T/adb/omk_control/update.note"; run; check "update note" "⬆️ OMK v1.3.0 available"
rm "$T/adb/omk_control/update.note"; run; case "$(desc)" in *available*) echo "FAIL note not cleared"; fail=1;; *) echo "ok   note cleared";; esac
setup; omk; run; check "inactive" "💤 Inactive"
[ "$(grep -c '^description=' "$T/adb/modules/omk_control/module.prop")" = 1 ] && echo "ok   single description line" || { echo FAIL; fail=1; }
[ -f "$T/adb/omk_control/status.log" ] && grep -q "unchanged\|written" "$T/adb/omk_control/status.log" && echo "ok   status.log written" || { echo "FAIL status.log"; fail=1; }
exit $fail
