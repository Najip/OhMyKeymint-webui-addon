#!/bin/sh
# Fixture test for selfupdate.sh: URL rules, zip check, installer call with the no-questions marker, remove/keep.
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_TMP="$T/tmp"
mkdir -p "$T/adb/omk_control" "$T/adb/modules/omk_control" "$T/tmp" "$T/bin" "$T/pkg"
printf 'id=omk_control\nversion=v9.9.9\n' > "$T/pkg/module.prop"; (cd "$T/pkg" && zip -q "$T/good.zip" module.prop)
printf 'id=someone_else\nversion=v1\n' > "$T/pkg/module.prop"; (cd "$T/pkg" && zip -q "$T/bad.zip" module.prop)
R() { sh module/selfupdate.sh "$@"; }
val() { printf '%s\n' "$1" | sed -n 's/^UPD_RESULT=//p'; }
GOOD="https://github.com/Najip/OhMyKeymint-webui-addon/releases/download/v9.9.9/OhMyKeymint-webui-addon-v9.9.9.zip"

chk "other hosts refused" '[ "$(val "$(R fetch https://example.com/a.zip)")" = badurl ]'
chk "other repos refused" '[ "$(val "$(R fetch https://github.com/someone/else/releases/download/v1/a.zip)")" = badurl ]'
chk "http refused" '[ "$(val "$(R fetch http://github.com/Najip/OhMyKeymint-webui-addon/releases/download/v1/a.zip)")" = badurl ]'
chk "odd characters refused" '[ "$(val "$(R fetch "$GOOD;reboot")")" = badurl ]'

# a fake curl that copies a prepared zip
printf '#!/bin/sh\nwhile [ $# -gt 1 ]; do [ "$1" = "-o" ] && out="$2"; shift; done\ncp "$FAKE_ZIP" "$out"\n' > "$T/bin/curl"; chmod +x "$T/bin/curl"
chk "good download accepted and checked" 'FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" R fetch "$GOOD" | grep -q "UPD_RESULT=ok" && [ -f "$T/tmp/omk_control_update.zip" ]'
chk "someone else's zip refused and removed" '[ "$(FAKE_ZIP="$T/bad.zip" PATH="$T/bin:$PATH" val "$(FAKE_ZIP="$T/bad.zip" PATH="$T/bin:$PATH" R fetch "$GOOD")")" = badzip ] && [ ! -f "$T/tmp/omk_control_update.zip" ]'

# a fake manager that records whether the no-questions marker was present
printf '#!/bin/sh\n[ -f "$OMK_TEST_ADB/omk_control/auto_update" ] && echo "marker present" || echo "marker missing"\necho "installing $1"\nexit ${FAKE_RC:-0}\n' > "$T/bin/mgr"; chmod +x "$T/bin/mgr"
export OMK_TEST_MANAGER="$T/bin/mgr"
chk "install runs the manager with the marker" '[ "$(val "$(R install "$T/good.zip")")" = ok ] && grep -q "marker present" "$T/adb/omk_control/update.log" && grep -q "installing $T/good.zip" "$T/adb/omk_control/update.log"'
# customize.sh of the new version writes install_state; the updater passes it on as UPD_APPLY
printf '#!/bin/sh\nprintf "%%s\\n" "$FAKE_STATE" > "$OMK_TEST_ADB/omk_control/install_state"\nexit 0\n' > "$T/bin/mgr2"; chmod +x "$T/bin/mgr2"
applyof() { printf '%s\n' "$1" | sed -n 's/^UPD_APPLY=//p'; }
chk "hot install reported as hot" '[ "$(OMK_TEST_MANAGER="$T/bin/mgr2" FAKE_STATE=hot applyof "$(OMK_TEST_MANAGER="$T/bin/mgr2" FAKE_STATE=hot R install "$T/good.zip")")" = hot ]'
chk "reboot install reported as reboot" '[ "$(applyof "$(OMK_TEST_MANAGER="$T/bin/mgr2" FAKE_STATE=reboot R install "$T/good.zip")")" = reboot ]'
chk "no state written + pending marker -> reboot" 'touch "$T/adb/modules/omk_control/update"; [ "$(applyof "$(R install "$T/good.zip")")" = reboot ]; rm -f "$T/adb/modules/omk_control/update"'
chk "no state written, nothing pending -> hot" '[ "$(applyof "$(R install "$T/good.zip")")" = hot ]'
chk "a failed install prints no UPD_APPLY" '[ -z "$(applyof "$(FAKE_RC=3 R install "$T/good.zip")")" ]'
# the line in customize.sh that writes install_state (HOT_OK=1 -> hot, anything else -> reboot)
sed -n '/^# Tell the WebUI updater how this install ended/,/^printf/p' module/customize.sh > "$T/state.sh"
chk "customize.sh writes hot when the hot install worked" '( HOT_OK=1; HOME_DIR="$T/adb/omk_control"; . "$T/state.sh" ); [ "$(cat "$T/adb/omk_control/install_state")" = hot ]'
chk "customize.sh writes reboot when it did not" '( HOT_OK=0; HOME_DIR="$T/adb/omk_control"; . "$T/state.sh" ); [ "$(cat "$T/adb/omk_control/install_state")" = reboot ]'
chk "marker is gone afterwards" '[ ! -f "$T/adb/omk_control/auto_update" ]'
chk "failed install reported, marker still removed" '[ "$(FAKE_RC=3 val "$(FAKE_RC=3 R install "$T/good.zip")")" = failed ] && [ ! -f "$T/adb/omk_control/auto_update" ]'
chk "foreign zip never reaches the manager" '[ "$(val "$(R install "$T/bad.zip")")" = badzip ]'
chk "downloaded zip is deleted after install" 'cp "$T/good.zip" "$T/tmp/omk_control_update.zip"; R install >/dev/null; [ ! -f "$T/tmp/omk_control_update.zip" ]'
unset OMK_TEST_MANAGER
chk "no manager found -> says so" '[ "$(val "$( (OMK_TEST_MANAGER=""; export OMK_TEST_MANAGER; R install "$T/good.zip") )")" = nomanager ] || command -v magisk >/dev/null 2>&1 || [ -x /data/adb/ksud ]'

chk "remove marks the module" 'R remove >/dev/null; [ -f "$T/adb/modules/omk_control/remove" ]'
chk "keep undoes it" 'R keep >/dev/null; [ ! -f "$T/adb/modules/omk_control/remove" ]'

# no curl, no wget on PATH: the root manager's busybox wget is used (here a fake busybox found on PATH)
mkdir -p "$T/only"; for c in rm sh cat cp grep tail cut; do for d in /bin /usr/bin; do [ -x "$d/$c" ] && { ln -sf "$d/$c" "$T/only/$c"; break; }; done; done
printf '#!/bin/sh\n[ "$1" = wget ] || exit 1\nwhile [ $# -gt 1 ]; do [ "$1" = "-O" ] && out="$2"; shift; done\necho "$*" > "$out.url"; cp "$FAKE_ZIP" "$out"\n' > "$T/only/busybox"; chmod +x "$T/only/busybox"
sed -n '/^dl_tools() {/,/^}/p;/^dl_get() {/,/^}/p' module/selfupdate.sh > "$T/dl.sh"
chk "busybox wget used when curl is missing" '( PATH="$T/only"; FAKE_ZIP="$T/good.zip"; export FAKE_ZIP; . "$T/dl.sh"; dl_get "$GOOD" "$T/got.zip" ) && [ -s "$T/got.zip" ] && grep -q "releases/download" "$T/got.zip.url"'
chk "no downloader at all -> dl_tools is empty" '[ -z "$( PATH="$T/none"; . "$T/dl.sh"; dl_tools )" ] || [ -x /data/adb/ksu/bin/busybox ]'
# our dl.jar (run with app_process) is tried first; a fake app_process stands in for Android's
: > "$T/dl.jar"
printf '#!/bin/sh\n[ "$CLASSPATH" = "$EXPECT_JAR" ] || exit 9\nshift; [ "$1" = najip.dl.Main ] || exit 9\n[ -n "$FAIL_DEX" ] && { echo "IOException: no route" >&2; exit 4; }\ncp "$FAKE_ZIP" "$3"; echo "DL_OK 1"\n' > "$T/app_process"; chmod +x "$T/app_process"
chk "dl.jar comes first" '[ "$( DL_JAR="$T/dl.jar" DL_APP="$T/app_process"; . "$T/dl.sh"; dl_tools | head -n 1 )" = dex ]'
chk "dl.jar downloads the file" '( DL_JAR="$T/dl.jar" DL_APP="$T/app_process" EXPECT_JAR="$T/dl.jar" FAKE_ZIP="$T/good.zip"; export EXPECT_JAR FAKE_ZIP; . "$T/dl.sh"; dl_get "$GOOD" "$T/dex.zip" ) && [ -s "$T/dex.zip" ]'
chk "dl.jar fails -> next tool, and the reason is kept" '( PATH="$T/only"; DL_JAR="$T/dl.jar" DL_APP="$T/app_process" EXPECT_JAR="$T/dl.jar" FAKE_ZIP="$T/good.zip" FAIL_DEX=1; export EXPECT_JAR FAKE_ZIP FAIL_DEX; . "$T/dl.sh"; dl_get "$GOOD" "$T/fb.zip" ) && [ -s "$T/fb.zip" ]'
mkdir -p "$T/bare"; for c in rm sh cat cp grep tail cut; do ln -sf "$T/only/$c" "$T/bare/$c"; done
chk "all fail -> DL_ERR names each tool" '[ -n "$( PATH="$T/bare"; DL_JAR="$T/dl.jar" DL_APP="$T/app_process" EXPECT_JAR="$T/dl.jar" FAIL_DEX=1; export EXPECT_JAR FAIL_DEX; . "$T/dl.sh"; dl_get "$GOOD" "$T/x.zip" || echo "$DL_ERR" | grep "dex: IOException: no route" )" ]'
# live progress file for the WebUI
P="$T/adb/omk_control/update.progress"
FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" R fetch "$GOOD" >/dev/null
chk "progress: download steps written" 'grep -q "^- Downloading OhMyKeymint-webui-addon-v9.9.9.zip" "$P" && grep -q "^- Checked: it is this module" "$P"'
printf '#!/bin/sh\necho "installer says hello"\nexit ${FAKE_RC:-0}\n' > "$T/bin/mgr3"; chmod +x "$T/bin/mgr3"
OMK_TEST_MANAGER="$T/bin/mgr3" R install "$T/good.zip" >/dev/null
chk "progress: installer output streamed and kept in update.log" 'grep -q "installer says hello" "$P" && grep -q "installer says hello" "$T/adb/omk_control/update.log" && grep -q "^- Done" "$P"'
chk "progress: installer failure says so" '[ "$(FAKE_RC=7 OMK_TEST_MANAGER="$T/bin/mgr3" val "$(FAKE_RC=7 OMK_TEST_MANAGER="$T/bin/mgr3" R install "$T/good.zip")")" = failed ] && grep -q "installer failed (exit code 7)" "$P"'
FAKE_ZIP="$T/bad.zip" PATH="$T/bin:$PATH" R fetch "$GOOD" >/dev/null
chk "progress: wrong zip says so" 'grep -q "not this module" "$P"'
# SHA-256 from GitHub: a match passes, a mismatch deletes the file and fails, no hash given still works
H=$(sha256sum "$T/good.zip" | cut -d' ' -f1)
chk "sha256 match passes and says so" '[ "$(FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" val "$(FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" R fetch "$GOOD" "sha256:$H")")" = ok ] && grep -q "SHA-256 matches GitHub" "$P"'
chk "sha256 mismatch fails, file deleted" '[ "$(FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" val "$(FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" R fetch "$GOOD" "sha256:0000000000000000000000000000000000000000000000000000000000000000")")" = badhash ] && [ ! -f "$T/tmp/omk_control_update.zip" ] && grep -q "does not match GitHub" "$P"'
chk "no hash given: still downloads" '[ "$(FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" val "$(FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" R fetch "$GOOD")")" = ok ]'
chk "odd hash text is ignored, not run" '[ "$(FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" val "$(FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" R fetch "$GOOD" "\$(reboot)")")" = ok ]'
# Oh My Keymint itself (omk-fetch / omk-install): only qwq233's original from its own releases, always ends in reboot
OMKURL="https://github.com/qwq233/OhMyKeymint/releases/download/1.3.1-abc1234/OhMyKeymint-release-arm64-v8a-1.3.1-abc1234.zip"
printf 'id=oh_my_keymint\nversion=1.3.1-abc1234\nauthor=James Clef\nupdateJson=https://raw.githubusercontent.com/qwq233/OhMyKeymint/changelog/update.json\n' > "$T/pkg/module.prop"; (cd "$T/pkg" && zip -q "$T/omk.zip" module.prop)
printf 'id=oh_my_keymint\nversion=9\nauthor=Someone\nupdateJson=https://raw.githubusercontent.com/someone/fork/main/update.json\n' > "$T/pkg/module.prop"; (cd "$T/pkg" && zip -q "$T/fork.zip" module.prop)
chk "omk: this addon's own release link refused" '[ "$(val "$(R omk-fetch "$GOOD")")" = badurl ]'
chk "omk: the original OMK release accepted" '[ "$(FAKE_ZIP="$T/omk.zip" PATH="$T/bin:$PATH" val "$(FAKE_ZIP="$T/omk.zip" PATH="$T/bin:$PATH" R omk-fetch "$OMKURL")")" = ok ] && [ -f "$T/tmp/omk_original_update.zip" ] && grep -q "the original Oh My Keymint" "$P"'
chk "omk: a fork's zip refused" '[ "$(FAKE_ZIP="$T/fork.zip" PATH="$T/bin:$PATH" val "$(FAKE_ZIP="$T/fork.zip" PATH="$T/bin:$PATH" R omk-fetch "$OMKURL")")" = badzip ] && [ ! -f "$T/tmp/omk_original_update.zip" ]'
chk "omk: this addon's zip refused" '[ "$(FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" val "$(FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" R omk-fetch "$OMKURL")")" = badzip ]'
FAKE_ZIP="$T/omk.zip" PATH="$T/bin:$PATH" R omk-fetch "$OMKURL" >/dev/null
export OMK_TEST_MANAGER="$T/bin/mgr"; O=$(R omk-install)
chk "omk: install runs the manager, no marker, ends in reboot" '[ "$(val "$O")" = ok ] && [ "$(applyof "$O")" = reboot ] && grep -q "marker missing" "$T/adb/omk_control/omk_update.log" && [ ! -f "$T/tmp/omk_original_update.zip" ]'
chk "omk: a failed install says so" 'cp "$T/omk.zip" "$T/tmp/omk_original_update.zip"; [ "$(FAKE_RC=2 val "$(FAKE_RC=2 R omk-install)")" = failed ]'
# Play Integrity provider (pif-fetch / pif-install): KOWX712's and osm0sis's own releases and the Canary forks only
mkpif() {  # file id name updateJson
  rm -rf "$T/pp"; mkdir -p "$T/pp"; printf 'id=%s\nname=%s\nversion=v1\nversionCode=1\n' "$2" "$3" > "$T/pp/module.prop"
  [ -n "$4" ] && printf 'updateJson=%s\n' "$4" >> "$T/pp/module.prop"; (cd "$T/pp" && zip -q "$T/$1" module.prop)
}
mkpif kow.zip playintegrityfix 'Play Integrity Fix [INJECT]' https://fastly.jsdelivr.net/gh/KOWX712/playintegrityfix@inject_s/update.json
mkpif kowcan.zip playintegrityfix 'Play Integrity Fix [INJECT]' https://github.com/Najip/PlayIntegrityFix/releases/download/Canary/update.json
mkpif kowmain.zip playintegrityfix 'Play Integrity Fix' ''
mkpif fork19.zip playintegrityfix 'Play Integrity Fork' https://raw.githubusercontent.com/osm0sis/PlayIntegrityFork/main/update.json
mkpif forkcan.zip playintegrityfork 'Play Integrity Fork' https://github.com/Najip-dev/PlayIntegrityFork/releases/download/Canary/update.json
mkpif stranger.zip playintegrityfix 'Play Integrity Fix' https://example.com/update.json
mkpif notpif.zip playintegrityfork 'Something Else' ''
KOWREL="https://github.com/KOWX712/PlayIntegrityFix/releases/download/v4.9-inject-s/PlayIntegrityFix_v4.9-inject-s.zip"
KOWCAN="https://github.com/Najip/PlayIntegrityFix/releases/download/Canary/PlayIntegrityFix-v4.9-inject-s-Canary-261211-84bd463.zip"
FORKREL="https://github.com/osm0sis/PlayIntegrityFork/releases/download/v19/PlayIntegrityFork-v19.zip"
FORKCAN="https://github.com/Najip-dev/PlayIntegrityFork/releases/download/Canary/PlayIntegrityFork-v19-Canary-261211-ae1aa8e.zip"
pf() { FAKE_ZIP="$T/$1" PATH="$T/bin:$PATH" R pif-fetch "$2"; }
chk "pif: this addon's release link refused" '[ "$(val "$(R pif-fetch "$GOOD")")" = badurl ]'
chk "pif: another fork's Canary refused" '[ "$(val "$(R pif-fetch https://github.com/someone/PlayIntegrityFix/releases/download/Canary/a.zip)")" = badurl ]'
chk "pif: a fork's other tags refused" '[ "$(val "$(R pif-fetch https://github.com/Najip/PlayIntegrityFix/releases/download/v1/a.zip)")" = badurl ]'
chk "pif: KOWX712 release accepted" '[ "$(val "$(pf kow.zip "$KOWREL")")" = ok ] && [ -f "$T/tmp/omk_pif_update.zip" ]'
chk "pif: KOWX712 non-inject (no update link) accepted" '[ "$(val "$(pf kowmain.zip "https://github.com/KOWX712/PlayIntegrityFix/releases/download/v19.2/PlayIntegrityFix_v19.2.zip")")" = ok ]'
chk "pif: Canary of PIF Inject accepted" '[ "$(val "$(pf kowcan.zip "$KOWCAN")")" = ok ]'
chk "pif: osm0sis v19 (old id) accepted" '[ "$(val "$(pf fork19.zip "$FORKREL")")" = ok ]'
chk "pif: Canary of PIFork (new id) accepted" '[ "$(val "$(pf forkcan.zip "$FORKCAN")")" = ok ]'
mkpif forkold.zip playintegrityfork 'Play Integrity Fork' https://github.com/AndroidGamingWiki/PlayIntegrityFork/releases/download/Canary/update.json
chk "pif: a PIFork Canary built before the fork moved still accepted" '[ "$(val "$(pf forkold.zip "$FORKCAN")")" = ok ]'
chk "pif: the old fork address itself refused" '[ "$(val "$(R pif-fetch https://github.com/AndroidGamingWiki/PlayIntegrityFork/releases/download/Canary/a.zip)")" = badurl ]'
chk "pif: PIFork id from the KOWX712 address refused" '[ "$(val "$(pf forkcan.zip "$KOWCAN")")" = badzip ] && [ ! -f "$T/tmp/omk_pif_update.zip" ]'
chk "pif: unknown update link refused" '[ "$(val "$(pf stranger.zip "$KOWREL")")" = badzip ]'
chk "pif: not a Play Integrity module refused" '[ "$(val "$(pf notpif.zip "$FORKCAN")")" = badzip ]'
chk "pif: this addon's zip refused" '[ "$(val "$(pf good.zip "$KOWREL")")" = badzip ]'
export OMK_TEST_MANAGER="$T/bin/mgr"
pf kowcan.zip "$KOWCAN" >/dev/null; O=$(R pif-install '' playintegrityfix)
chk "pif: install runs the manager, no marker, ends in reboot" '[ "$(val "$O")" = ok ] && [ "$(applyof "$O")" = reboot ] && grep -q "marker missing" "$T/adb/omk_control/pif_update.log" && [ ! -f "$T/tmp/omk_pif_update.zip" ]'
chk "pif: same id -> nothing removed" 'mkdir -p "$T/adb/modules/playintegrityfix"; R pif-install "$T/kow.zip" playintegrityfix >/dev/null; [ ! -f "$T/adb/modules/playintegrityfix/remove" ]'
# Canary (playintegrityfork) back to Release v19 (playintegrityfix): the Canary copy goes, its settings come along
mkdir -p "$T/adb/modules/playintegrityfork" "$T/adb/modules_update/playintegrityfix"; echo '{"custom":1}' > "$T/adb/modules/playintegrityfork/custom.pif.json"
printf 'id=playintegrityfork\nname=Play Integrity Fork\nauthor=osm0sis\n' > "$T/adb/modules/playintegrityfork/module.prop"
O=$(R pif-install "$T/fork19.zip" playintegrityfork)
chk "pif: id change -> old one marked for removal" '[ "$(val "$O")" = ok ] && [ -f "$T/adb/modules/playintegrityfork/remove" ] && grep -q "playintegrityfork is removed at the next reboot" "$P"'
chk "pif: id change -> custom.pif.json carried over" 'grep -q custom "$T/adb/modules_update/playintegrityfix/custom.pif.json"'
mkdir -p "$T/adb/modules/kowx"; printf 'id=playintegrityfix\nname=Play Integrity Fix [INJECT]\nauthor=KOWX712\n' > "$T/adb/modules/kowx/module.prop"
chk "pif: PIF Inject is never removed by a switch" 'rm -rf "$T/adb/modules/playintegrityfix"; mv "$T/adb/modules/kowx" "$T/adb/modules/playintegrityfix"; R pif-install "$T/forkcan.zip" playintegrityfix >/dev/null; [ ! -f "$T/adb/modules/playintegrityfix/remove" ]'
chk "pif: odd installed id ignored" 'mkdir -p "$T/adb/modules/omk_control"; rm -f "$T/adb/modules/omk_control/remove"; R pif-install "$T/kow.zip" omk_control >/dev/null; [ ! -f "$T/adb/modules/omk_control/remove" ]'
# PIF Inject now sits on the id playintegrityfix, and Play Integrity Fork v19 carries that id too: its zip would take PIF
# Inject's place. Refused unless that was asked for (replace); nothing is installed, marked or kept for Revert.
chk "pif: a zip with another provider's id is refused" 'rm -f "$T/adb/modules/playintegrityfork/remove"; O=$(R pif-install "$T/fork19.zip" playintegrityfork); [ "$(val "$O")" = clash ] && [ ! -f "$T/adb/modules/playintegrityfork/remove" ] && grep -q "would replace" "$P"'
chk "pif: ...and goes through when replacing was asked for" '[ "$(val "$(R pif-install "$T/fork19.zip" playintegrityfork replace)")" = ok ]'
chk "pif: a failed install removes nothing" 'rm -f "$T/adb/modules/playintegrityfork/remove"; [ "$(FAKE_RC=2 val "$(FAKE_RC=2 R pif-install "$T/fork19.zip" playintegrityfork replace)")" = failed ] && [ ! -f "$T/adb/modules/playintegrityfork/remove" ]'
# Live apply: a fake manager that stages like KernelSU / Magisk (modules_update/<id> + an "update" marker on the live one)
printf '#!/bin/sh\nid=$(unzip -p "$1" module.prop | sed -n "s/^id=//p")\nrm -rf "$OMK_TEST_ADB/modules_update/$id"; mkdir -p "$OMK_TEST_ADB/modules_update/$id" "$OMK_TEST_ADB/modules/$id"\nunzip -o -q "$1" -d "$OMK_TEST_ADB/modules_update/$id"\ntouch "$OMK_TEST_ADB/modules/$id/update"\n' > "$T/bin/mgrstage"; chmod +x "$T/bin/mgrstage"
printf '#!/bin/sh\necho "$*" >> "$KILL_LOG"\n' > "$T/bin/killall"; chmod +x "$T/bin/killall"
mkz() {  # file version zygisk-bytes
  rm -rf "$T/pz"; mkdir -p "$T/pz/zygisk"; printf 'id=playintegrityfix\nname=Play Integrity Fix [INJECT]\nversion=%s\nversionCode=%s\nupdateJson=https://github.com/Najip/PlayIntegrityFix/releases/download/Canary/update.json\n' "$2" "$4" > "$T/pz/module.prop"
  printf '%s' "$3" > "$T/pz/zygisk/arm64-v8a.so"; echo "dex $2" > "$T/pz/classes.dex"; (cd "$T/pz" && zip -q -r "$T/$1" .)
}
mkz live1.zip v1-Canary NATIVE_A 26121109; mkz live2.zip v2-Canary NATIVE_A 26121209; mkz live3.zip v3-Canary NATIVE_B 26121309
L="$T/adb/modules/playintegrityfix"; rm -rf "$L" "$T/adb/modules_update"; mkdir -p "$L"; (cd "$L" && unzip -q -o "$T/live1.zip"); echo '{"mine":1}' > "$L/custom.pif.json"
printf '#boot=x\nplayintegrityfix|26121109|1\nother|5|1\n' > "$T/adb/omk_control/boot_modules.txt"
export KILL_LOG="$T/kill.log"; : > "$KILL_LOG"
O=$(OMK_TEST_MANAGER="$T/bin/mgrstage" PATH="$T/bin:$PATH" R pif-install "$T/live2.zip" playintegrityfix)
chk "pif live: same Zygisk code -> hot" '[ "$(val "$O")" = ok ] && [ "$(applyof "$O")" = hot ]'
chk "pif live: new files in place, staged copy and marker gone" 'grep -q "dex v2" "$L/classes.dex" && grep -q "^version=v2-Canary" "$L/module.prop" && [ ! -d "$T/adb/modules_update/playintegrityfix" ] && [ ! -f "$L/update" ]'
chk "pif live: user files kept" 'grep -q mine "$L/custom.pif.json"'
chk "pif live: boot snapshot follows, other lines untouched" 'grep -qx "playintegrityfix|26121209|1" "$T/adb/omk_control/boot_modules.txt" && grep -qx "other|5|1" "$T/adb/omk_control/boot_modules.txt"'
chk "pif live: DroidGuard and the Play Store restarted" 'grep -qx com.google.android.gms.unstable "$KILL_LOG" && grep -qx com.android.vending "$KILL_LOG"'
# Revert: the update kept a copy of v1; going back puts it in place live (same Zygisk code), keeps the user's settings
chk "revert: the update kept the version it replaced" 'R prev pif | grep -qx "PREV_VERSION=v1-Canary" && R prev pif | grep -qx "PREV_ID=playintegrityfix"'
echo '{"mine":2}' > "$L/custom.pif.json"; : > "$KILL_LOG"
O=$(PATH="$T/bin:$PATH" R pif-revert playintegrityfix)
chk "revert: back to v1, live" '[ "$(val "$O")" = ok ] && [ "$(applyof "$O")" = hot ] && grep -q "^version=v1-Canary" "$L/module.prop" && grep -q "dex v1" "$L/classes.dex" && [ ! -d "$T/adb/modules_update/playintegrityfix" ] && [ ! -f "$L/update" ]'
chk "revert: current settings files kept" 'grep -q "mine\":2" "$L/custom.pif.json"'
chk "revert: the replaced v2 is kept, so it can be undone" 'R prev pif | grep -qx "PREV_VERSION=v2-Canary"'
O=$(PATH="$T/bin:$PATH" R pif-revert playintegrityfix)
chk "revert again: v2 back" 'grep -q "^version=v2-Canary" "$L/module.prop" && R prev pif | grep -qx "PREV_VERSION=v1-Canary"'
chk "revert: nothing kept -> noprev" '[ "$(val "$(R omk-revert)")" = noprev ] || [ -f "$T/adb/omk_control/prev/omk/info" ]'
printf 'PREV_ID=$(touch %s)\nPREV_VERSION=x\n' "$T/pwned" > "$T/adb/omk_control/prev/pif/info.bad"
mv "$T/adb/omk_control/prev/pif/info" "$T/adb/omk_control/prev/pif/info.ok"; mv "$T/adb/omk_control/prev/pif/info.bad" "$T/adb/omk_control/prev/pif/info"
chk "revert: the kept info is never run" '[ "$(val "$(PATH="$T/bin:$PATH" R pif-revert playintegrityfix)")" = noprev ] && [ ! -f "$T/pwned" ]'
mv "$T/adb/omk_control/prev/pif/info.ok" "$T/adb/omk_control/prev/pif/info"
# A second provider next to the running one (PIF Inject + Play Integrity Fork): installed on but paused (hot swap).
# Hot swap is for KernelSU and APatch (pif_pick.sh says why); tests/pif_pair.test.sh has the other managers.
export OMK_TEST_MGR=ksu
rm -rf "$T/pk"; mkdir -p "$T/pk/zygisk"; printf 'id=playintegrityfork\nname=Play Integrity Fork\nauthor=osm0sis\nversion=v20-Canary\nversionCode=26121200\nupdateJson=https://github.com/Najip-dev/PlayIntegrityFork/releases/download/Canary/update.json\n' > "$T/pk/module.prop"
echo so > "$T/pk/zygisk/arm64-v8a.so"; echo "fork dex 20" > "$T/pk/classes.dex"; (cd "$T/pk" && zip -q -r "$T/fork.zip" .)
F="$T/adb/modules/playintegrityfork"; FS="$T/adb/modules_update/playintegrityfork"; SO="$T/adb/pif_script_only"
rm -rf "$F" "$FS"
O=$(OMK_TEST_MANAGER="$T/bin/mgrstage" PATH="$T/bin:$PATH" R pif-install "$T/fork.zip" "" off)
chk "second provider: installed paused, the running one untouched, no reboot" '[ "$(val "$O")" = ok ] && printf "%s\n" "$O" | grep -qx "UPD_WHY=off" && [ ! -f "$FS/disable" ] && [ -f "$FS/classes.dex.omkpause" ] && [ ! -f "$FS/classes.dex" ] && [ ! -f "$L/disable" ] && [ ! -f "$SO" ]'
chk "the pick is kept" '[ "$(cat "$T/adb/omk_control/pif_pick")" = playintegrityfix ]'
# make the staged copy live, as a boot would
rm -rf "$F"; mv "$FS" "$F"; rm -f "$F/update"
: > "$KILL_LOG"; O=$(PATH="$T/bin:$PATH" R pif-use playintegrityfork playintegrityfix playintegrityfork)
chk "hot swap to Fork: both on, Fork resumed, PIF Inject paused by its own switch, Play services restarted" 'printf "%s\n" "$O" | grep -qx "PICK_HOT=1" && [ -f "$F/classes.dex" ] && [ ! -f "$F/classes.dex.omkpause" ] && [ -f "$SO" ] && [ ! -f "$L/disable" ] && [ ! -f "$F/disable" ] && grep -qx com.google.android.gms.unstable "$KILL_LOG"'
chk "status: PIF Inject paused, not a conflict" 'S=$(sh module/pif_check.sh); printf "%s\n" "$S" | grep -q "^PIF_MOD=playintegrityfix|.*|paused|.*|1$" && printf "%s\n" "$S" | grep -qx "PIF_CONFLICT=" && printf "%s\n" "$S" | grep -qx "PIF_PICK=playintegrityfork"'
R pif-use playintegrityfix playintegrityfix playintegrityfork >/dev/null
chk "hot swap back: PIF Inject resumed, Fork paused" '[ ! -f "$SO" ] && [ -f "$F/classes.dex.omkpause" ] && [ ! -f "$F/classes.dex" ]'
: > "$SO"; rm -f "$T/adb/omk_control/pif_so_ours"; R pif-use playintegrityfix playintegrityfix playintegrityfork >/dev/null
chk "a script-only mode set in PIF's own WebUI is left alone" '[ -f "$SO" ]'
rm -f "$SO"
chk "pif-use: odd ids ignored" '[ "$(val "$(R pif-use x "../x" "a;b")")" = "" ] && [ ! -e "$T/adb/x" ]'
# an update of the paused one. It is loaded (paused, not off), so it follows the same rule as a running one: its Zygisk
# code is the same -> in place now, still paused (its new classes.dex set aside), no reboot
sed -i 's/v20-Canary/v21-Canary/' "$T/pk/module.prop"; echo "fork dex 21" > "$T/pk/classes.dex"; rm -f "$T/fork2.zip"; (cd "$T/pk" && zip -q -r "$T/fork2.zip" .)
O=$(OMK_TEST_MANAGER="$T/bin/mgrstage" PATH="$T/bin:$PATH" R pif-install "$T/fork2.zip" playintegrityfork)
chk "update while paused: in place, still paused, no reboot" '[ "$(applyof "$O")" = hot ] && grep -q v21-Canary "$F/module.prop" && [ ! -f "$F/classes.dex" ] && grep -q "dex 21" "$F/classes.dex.omkpause" && [ ! -d "$FS" ]'
# boot after an update outside the WebUI brought classes.dex back: sync pauses it again
echo "fork dex 22" > "$F/classes.dex"; sh module/pif_pick.sh sync
chk "boot sync: pick applied again" '[ ! -f "$F/classes.dex" ] && grep -q "dex 22" "$F/classes.dex.omkpause"'
# a switched-off one (plain way) is still updated in place and stays off
cp "$T/pk/module.prop" "$F/"; : > "$F/disable"; rm -f "$T/adb/omk_control/pif_pick"; mv "$F/classes.dex.omkpause" "$F/classes.dex"
sed -i 's/v21-Canary/v22-Canary/' "$T/pk/module.prop"; rm -f "$T/fork3.zip"; (cd "$T/pk" && zip -q -r "$T/fork3.zip" .)
O=$(OMK_TEST_MANAGER="$T/bin/mgrstage" PATH="$T/bin:$PATH" R pif-install "$T/fork3.zip" playintegrityfork)
chk "update while switched off: in place, still off, no reboot" '[ "$(applyof "$O")" = hot ] && grep -q v22-Canary "$F/module.prop" && [ -f "$F/disable" ] && [ ! -d "$FS" ]'
: > "$F/remove"; R pif-use playintegrityfork playintegrityfix playintegrityfork >/dev/null
chk "pif-use: picking one also cancels its pending removal" '[ ! -f "$F/remove" ] && [ ! -f "$F/disable" ]'
# uninstall of this module: the picked one keeps running, the other is switched off the plain way and nothing stays paused
sh module/pif_pick.sh release
chk "release: Fork (picked) on, PIF Inject off by the manager, no pause left" '[ ! -f "$F/disable" ] && [ -f "$L/disable" ] && [ ! -f "$SO" ] && [ -f "$F/classes.dex" ] && [ ! -f "$T/adb/omk_control/pif_pick" ]'
rm -f "$L/disable"; rm -rf "$F" "$FS"
: > "$KILL_LOG"
O=$(OMK_TEST_MANAGER="$T/bin/mgrstage" PATH="$T/bin:$PATH" R pif-install "$T/live3.zip" playintegrityfix)
chk "pif live: changed Zygisk code -> reboot, says why" '[ "$(applyof "$O")" = reboot ] && printf "%s\n" "$O" | grep -qx "UPD_WHY=zygisk" && grep -q "Zygisk code changed" "$P"'
chk "pif live: ...and it stays staged for the manager, nothing restarted" 'grep -q "dex v2" "$L/classes.dex" && [ -d "$T/adb/modules_update/playintegrityfix" ] && [ -f "$L/update" ] && [ ! -s "$KILL_LOG" ]'
# Oh My Keymint from the Canary release, and its live apply through OMK's own restart markers
OMKCAN="https://github.com/Najip/OhMyKeymint/releases/download/Canary/OhMyKeymint-release-arm64-v8a-1.3.0-de7d06e-Canary.zip"
printf 'id=oh_my_keymint\nversion=1.3.0-de7d06e-Canary\nversionCode=188\nauthor=James Clef\nupdateJson=https://github.com/Najip/OhMyKeymint/releases/download/Canary/update.json\n' > "$T/pkg/module.prop"; (cd "$T/pkg" && zip -q "$T/omkcan.zip" module.prop)
chk "omk: the Canary release accepted" '[ "$(FAKE_ZIP="$T/omkcan.zip" PATH="$T/bin:$PATH" val "$(FAKE_ZIP="$T/omkcan.zip" PATH="$T/bin:$PATH" R omk-fetch "$OMKCAN")")" = ok ]'
chk "omk: another tag of the fork refused" '[ "$(val "$(R omk-fetch https://github.com/Najip/OhMyKeymint/releases/download/v1/a.zip)")" = badurl ]'
chk "omk: a Canary link in a fork zip still refused" '[ "$(FAKE_ZIP="$T/fork.zip" PATH="$T/bin:$PATH" val "$(FAKE_ZIP="$T/fork.zip" PATH="$T/bin:$PATH" R omk-fetch "$OMKCAN")")" = badzip ]'
mkomk() {  # file version service-text
  rm -rf "$T/po"; mkdir -p "$T/po/libs/arm64-v8a"; printf 'id=oh_my_keymint\nversion=%s\nversionCode=1\nauthor=James Clef\nupdateJson=https://github.com/Najip/OhMyKeymint/releases/download/Canary/update.json\n' "$2" > "$T/po/module.prop"
  echo "$3" > "$T/po/service.sh"; for f in post-fs-data.sh daemon daemon-injector sepolicy.rule; do echo "same $f" > "$T/po/$f"; done
  echo "bin $2" > "$T/po/libs/arm64-v8a/keymint"; (cd "$T/po" && zip -q -r "$T/$1" .)
}
mkomk omk1.zip v1 boot-A; mkomk omk2.zip v2 boot-A; mkomk omk3.zip v3 boot-B
OL="$T/adb/modules/oh_my_keymint"; OS="$T/adb/omk"; rm -rf "$OL" "$T/adb/modules_update"; mkdir -p "$OL" "$OS"; (cd "$OL" && unzip -q -o "$T/omk1.zip")
sleep 300 & DPID=$!; echo "$DPID" > "$OS/keymint-daemon.pid"
# a stand-in for OMK's daemons: takes restart.all as soon as it appears
( n=0; while [ ! -f "$OS/restart.all" ] && [ $n -lt 100 ]; do sleep 0.1; n=$((n+1)); done; rm -f "$OS/restart.all"; echo taken > "$T/restart.taken" ) &
O=$(OMK_TEST_MANAGER="$T/bin/mgrstage" OMK_RESTART_WAIT=5 R omk-install "$T/omk2.zip")
chk "omk live: same boot parts, running -> hot" '[ "$(val "$O")" = ok ] && [ "$(applyof "$O")" = hot ]'
chk "omk live: new binary in place, staged copy and marker gone" 'grep -q "bin v2" "$OL/libs/arm64-v8a/keymint" && [ ! -d "$T/adb/modules_update/oh_my_keymint" ] && [ ! -f "$OL/update" ]'
chk "omk live: OMK was asked to restart and took it" '[ -f "$T/restart.taken" ] && [ ! -f "$OS/restart.all" ] && grep -q "Restarted KeyMint and the keystore injector" "$P"'
O=$(OMK_TEST_MANAGER="$T/bin/mgrstage" OMK_RESTART_WAIT=1 R omk-install "$T/omk3.zip")
chk "omk live: a boot script changed -> reboot, left staged" '[ "$(applyof "$O")" = reboot ] && printf "%s\n" "$O" | grep -qx "UPD_WHY=boot" && grep -q "bin v2" "$OL/libs/arm64-v8a/keymint" && [ -d "$T/adb/modules_update/oh_my_keymint" ]'
rm -rf "$T/adb/modules_update"
O=$(OMK_TEST_MANAGER="$T/bin/mgrstage" OMK_RESTART_WAIT=1 R omk-install "$T/omk2.zip")
chk "omk live: restart not taken -> reboot" 'printf "%s\n" "$O" | grep -qx "UPD_WHY=restart" && [ "$(applyof "$O")" = reboot ]'
rm -f "$OS/restart.all"; kill "$DPID" 2>/dev/null; wait "$DPID" 2>/dev/null
O=$(OMK_TEST_MANAGER="$T/bin/mgrstage" OMK_RESTART_WAIT=1 R omk-install "$T/omk2.zip")
chk "omk live: OMK not running -> reboot" 'printf "%s\n" "$O" | grep -qx "UPD_WHY=stopped"'
# Security hardening regressions
chk "url traversal with .. refused" '[ "$(val "$(R fetch https://github.com/Najip/OhMyKeymint-webui-addon/releases/download/../../other/repo/a.zip)")" = badurl ]'
chk "pif-revert refuses .. id" '[ "$(val "$(R pif-revert ..)")" = failed ]'
mkdir -p "$T/adb/omk_control/prev/other/mod"; echo "PREV_ID=leak" > "$T/adb/omk_control/prev/other/info"; : > "$T/adb/omk_control/prev/other/mod/module.prop"
chk "prev refuses traversal/unknown kind" '[ -z "$(R prev ../prev/other)" ] && [ -z "$(R prev other)" ]'
FAKE_ZIP="$T/good.zip" PATH="$T/bin:$PATH" R fetch "$GOOD" >/dev/null
printf 'tampered' >> "$T/tmp/omk_control_update.zip"
chk "install refuses zip modified after fetch" '[ "$(val "$(R install)")" = badhash ] && [ ! -f "$T/tmp/omk_control_update.zip" ]'
rm -rf "$T"
exit $fail
