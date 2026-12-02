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
rm -rf "$T"
exit $fail
