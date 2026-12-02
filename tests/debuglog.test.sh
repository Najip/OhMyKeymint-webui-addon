#!/bin/sh
# Fixture test for debuglog.sh: the switch, gated log lines, snapshot without file contents, bug report fields, clear.
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg"
M="$T/adb/modules"; mkdir -p "$T/adb/omk_control" "$M/omk_control" "$M/oh_my_keymint" "$M/tricky_store" "$T/cfg"
cp module/*.sh "$M/omk_control/"
printf 'id=omk_control\nversion=v0.9.9\nversionCode=7\n' > "$M/omk_control/module.prop"
printf 'id=oh_my_keymint\nversion=v1.2\nauthor=James Clef\nupdateJson=https://raw.githubusercontent.com/qwq233/OhMyKeymint/main/u.json\n' > "$M/oh_my_keymint/module.prop"
printf 'id=tricky_store\nname=Tricky Store\nversion=v1\n' > "$M/tricky_store/module.prop"
echo "SECRET-KEYBOX-CONTENT" > "$T/cfg/keybox.xml"; echo "SECRET-TARGET-com.bank.app" > "$T/cfg/config.toml"
S() { sh "$M/omk_control/debuglog.sh" "$@"; }
LOG="$T/adb/omk_control/debug.log"

chk "off by default" 'S status | grep -q "^DBG_ON=0$"'
S log link "should not be written" >/dev/null
chk "log lines are ignored while it is off" '[ ! -f "$LOG" ]'
S on >/dev/null
chk "switched on" 'S status | grep -q "^DBG_ON=1$"'
S log link "hello world" >/dev/null
chk "log lines are written while it is on" 'grep -q "link: hello world" "$LOG"'
sh "$M/omk_control/link.sh" status >/dev/null; sh "$M/omk_control/link.sh" off >/dev/null
chk "link.sh notes its commands while on" 'grep -q "link: off ->" "$LOG"'
S snapshot >/dev/null
chk "snapshot has versions, OMK state, engines" 'grep -q "module: omk_control v0.9.9 (code 7)" "$LOG" && grep -q "OMK_STATE=ok" "$LOG" && grep -q "tricky_store:1" "$LOG"'
chk "snapshot lists OMK files by name and size only" 'grep -q "keybox.xml" "$LOG" && ! grep -q "SECRET" "$LOG"'
R=$(S report)
chk "report: form fields" 'printf "%s\n" "$R" | grep -q "^VERSION=v0.9.9$" && printf "%s\n" "$R" | grep -q "^OMK=v1.2 (ok)$" && printf "%s\n" "$R" | grep -q "^TEE=.*tricky_store:1" && printf "%s\n" "$R" | grep -q "^ROOT=" && printf "%s\n" "$R" | grep -q "^LOG_BEGIN$"'
chk "report: log follows LOG_BEGIN and has no file contents" 'printf "%s\n" "$R" | sed "1,/^LOG_BEGIN$/d" | grep -q "=== snapshot" && ! printf "%s\n" "$R" | grep -q SECRET'
S off >/dev/null
chk "switched off again" 'S status | grep -q "^DBG_ON=0$"'
S clear >/dev/null
chk "clear removes the log" '[ ! -f "$LOG" ]'
S snapshot >/dev/null
chk "snapshot works with the switch off (explicit action)" '[ -s "$LOG" ]'
# trimming: a log past ~200 KB is cut to its newest lines
i=0; while [ $i -lt 3000 ]; do echo "line $i padding padding padding padding padding padding padding padding padding"; i=$((i+1)); done > "$LOG"
S on >/dev/null; S log t "after big" >/dev/null
chk "a big log is trimmed" '[ "$(wc -l < "$LOG")" -le 1600 ] && grep -q "after big" "$LOG"'

rm -rf "$T"
exit $fail
