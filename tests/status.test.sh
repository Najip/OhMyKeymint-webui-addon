#!/bin/sh
# Fixture tests for module/status.sh (the line shown in the module manager)
cd "$(dirname "$0")/.."
fail=0
OFF="https://raw.githubusercontent.com/qwq233/OhMyKeymint/changelog/update.json"
setup() {
  T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg"
  mkdir -p "$T/adb/modules/omk_control" "$T/adb/modules" "$T/adb/omk_control" "$T/cfg"
  printf 'id=omk_control\nname=OMK Control\nversion=v1\ndescription=Control panel for OhMyKeymint.\n' > "$T/adb/modules/omk_control/module.prop"
  cp module/omk_check.sh module/status.sh "$T/adb/modules/omk_control/"
}
omk() { mkdir -p "$T/adb/modules/oh_my_keymint"; printf 'id=oh_my_keymint\nversion=v1.2.3\nauthor=James Clef\nupdateJson=%s\n' "$OFF" > "$T/adb/modules/oh_my_keymint/module.prop"; }
run() { sh "$T/adb/modules/omk_control/status.sh"; }
desc() { sed -n 's/^description=//p' "$T/adb/modules/omk_control/module.prop"; }
check() { # label pattern
  d=$(desc)
  case "$d" in *"$2"*) echo "ok   $1";; *) echo "FAIL $1: $d"; fail=1;; esac
}
setup; run; check "no OMK" "[🔍 No OMK found"; check "short description" "] WebUI addon for OhMyKeymint."
setup; omk; : > "$T/cfg/config.toml"; echo $$ > /dev/null; mkdir -p "$T/adb/omk"; echo $$ > "$T/adb/omk/keymint-daemon.pid"; run; check "active" "[✅ Active · OMK v1.2.3"
check "mfr missing" "🟡 RKP-Mfr-Auto-Match not installed"
R="$T/adb/modules/rkp_mfr_auto"; mkdir -p "$R"; printf 'version=v0.4.0\nupdateJson=https://raw.githubusercontent.com/Najip/RKP-Mfr-Auto-Match/main/update.json\n' > "$R/module.prop"
: > "$R/post-fs-data.sh"; echo "Zygisk (ReZygisk): mfr=Google" > "$R/last.log"; export OMK_TEST_BTIME=1 OMK_TEST_RKP_MARK="$T/none"
run; check "mfr installed" "🟢 RKP-Mfr-Auto-Match]"
touch "$R/disable"; run; check "mfr switched off" "⏸️ RKP-Mfr-Auto-Match disabled]"
rm -f "$R/disable" "$R/last.log"; run; check "mfr not working" "⚠️ RKP-Mfr-Auto-Match error]"
run; run; n=$(desc | grep -o '^\[' | wc -l); [ "$n" = "1" ] && echo "ok   idempotent (one prefix)" || { echo "FAIL idempotent: $(desc)"; fail=1; }
echo "⬆️ OMK-update: v1.3.0" > "$T/adb/omk_control/update.note"; run; check "update note" "⬆️ OMK-update: v1.3.0"
rm "$T/adb/omk_control/update.note"; run; case "$(desc)" in *available*) echo "FAIL note not cleared"; fail=1;; *) echo "ok   note cleared";; esac
setup; omk; run; check "inactive" "💤 Inactive"
[ "$(grep -c '^description=' "$T/adb/modules/omk_control/module.prop")" = 1 ] && echo "ok   single description line" || { echo FAIL; fail=1; }
[ -f "$T/adb/omk_control/status.log" ] && grep -q "unchanged\|written" "$T/adb/omk_control/status.log" && echo "ok   status.log written" || { echo "FAIL status.log"; fail=1; }
# linked on the OMK card: the same status shows there (without the OMK version), the original text stays, unlinking restores it
setup; omk; printf 'description=Custom keystore implementation\n' >> "$T/adb/modules/oh_my_keymint/module.prop"
cp module/link.sh "$T/adb/modules/omk_control/"; mkdir -p "$T/adb/modules/omk_control/webroot"; : > "$T/adb/modules/omk_control/webroot/index.html"
odesc() { sed -n 's/^description=//p' "$T/adb/modules/oh_my_keymint/module.prop"; }
run; case "$(odesc)" in "Custom keystore implementation") echo "ok   not linked -> OMK card untouched";; *) echo "FAIL untouched: $(odesc)"; fail=1;; esac
sh "$T/adb/modules/omk_control/link.sh" on >/dev/null; echo "⬆️ WebUI-update: v9.9.9 (Canary)" > "$T/adb/omk_control/self_update.note"; run
case "$(odesc)" in "[🧩 WebUI addon · 💤 Inactive · 🟡 RKP-Mfr-Auto-Match not installed · ⬆️ WebUI-update: v9.9.9 (Canary)] Custom keystore implementation") echo "ok   linked -> OMK card shows the status";; *) echo "FAIL linked: $(odesc)"; fail=1;; esac
check "our own card shows the update note too" "⬆️ WebUI-update: v9.9.9 (Canary)"
[ "$(desc)" = "🔗 Default WebUI of OhMyKeymint (open it from that card) · 💤 Inactive · 🟡 RKP-Mfr-Auto-Match not installed · ⬆️ WebUI-update: v9.9.9 (Canary)" ] && echo "ok   linked: one short line, points to the OMK card (no Action button in this build)" || { echo "FAIL linked line: $(desc)"; fail=1; }
: > "$T/adb/modules/omk_control/action.sh"; run
[ "$(desc)" = "🔗 Default WebUI of OhMyKeymint (open it from that card) · 💤 Inactive · 🟡 RKP-Mfr-Auto-Match not installed · ⬆️ WebUI-update: v9.9.9 (Canary) · ▶️ Action: optional quick health check." ] && echo "ok   built with the Action button: the line mentions it" || { echo "FAIL linked line with action: $(desc)"; fail=1; }
rm -f "$T/adb/modules/omk_control/action.sh"
[ ! -e "$T/adb/modules/omk_control/webroot" ] && echo "ok   own card has no webroot while linked" || { echo "FAIL own webroot still there"; fail=1; }
sh "$T/adb/modules/omk_control/link.sh" off >/dev/null; run
check "unlinked -> own card back to the separate text" "] WebUI addon for OhMyKeymint."
[ -f "$T/adb/modules/omk_control/webroot/index.html" ] && echo "ok   unlinked -> own webroot back" || { echo "FAIL own webroot missing"; fail=1; }
case "$(odesc)" in "Custom keystore implementation") echo "ok   unlinked -> original description back";; *) echo "FAIL restore: $(odesc)"; fail=1;; esac
# the StrongBox hide companion, when installed, is shown on the card after RKP; nothing when it is absent
setup; omk; : > "$T/cfg/config.toml"; mkdir -p "$T/adb/omk"; echo $$ > "$T/adb/omk/keymint-daemon.pid"
mkdir -p "$T/adb/modules/sbhide_ks2"; printf 'version=v0.1.0\nupdateJson=https://raw.githubusercontent.com/Najip/StrongBox-Hider/main/update.json\n' > "$T/adb/modules/sbhide_ks2/module.prop"
run; check "strongbox companion shown when installed" "🟢 StrongBox Hider"
rm -rf "$T/adb/modules/sbhide_ks2"; run; case "$(desc)" in *"StrongBox Hider"*) echo "FAIL shown when absent: $(desc)"; fail=1;; *) echo "ok   not shown when absent";; esac
# module.prop ships the same short text the status line uses
[ "$(sed -n 's/^description=//p' module/module.prop)" = "$(sed -n 's/^SHORT_SEPARATE="\(.*\)"$/\1/p' module/status.sh)" ] && echo "ok   module.prop description equals SHORT_SEPARATE" || { echo "FAIL module.prop description differs from SHORT_SEPARATE"; fail=1; }
exit $fail
