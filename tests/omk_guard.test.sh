#!/bin/sh
# Fixture tests for module/omk_guard.sh (OMK rejects injector.toml for one undocumented setting: routing then stops)
cd "$(dirname "$0")/.."
G="module/omk_guard.sh"
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
OFF="https://raw.githubusercontent.com/qwq233/OhMyKeymint/changelog/update.json"
FORK="https://raw.githubusercontent.com/ITxiao6666/OhMyKeymint/changelog/update.json"
T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg" OMK_TEST_TMP="$T/tmp"
M="$T/adb/modules/oh_my_keymint"
omk() { mkdir -p "$M" "$T/cfg"; printf 'id=oh_my_keymint\nname=Oh My Keymint\nversion=1.3.0\nauthor=James Clef\nupdateJson=%s\n' "$1" > "$M/module.prop"; }

# a file with what a fork leaves behind: two [main] settings and a [filter.*] table OMK does not know
bad_file() {
cat > "$T/cfg/injector.toml" <<'EOF'
# Targets: package (all users), package@user_id, or uid:full_android_uid.

version = 1

scoop = [
  "com.example.one",
  "com.example.two", # a comment
]

[main]
enabled = true
log_level = "debug"
attestation_generation_delay_ms = 0
operation_start_delay_ms = 0

[filter]
enabled = true
deny_packages = [
  "com.example.denied",
]
block_android_package = true
allow_unknown_package = false

[filter.system_app_contexts]
"com.oplus.engineermode" = "u:r:engineermode_app:s0"

[intercept]
get_security_level = true
get_key_entry = true
EOF
}

omk "$OFF"; bad_file
O=$(sh "$G" check)
chk "original OMK + fork leftovers: fixable" '[ "$(echo "$O" | sed -n s/^GUARD_STATE=//p)" = fixable ]'
chk "... names exactly the three settings" '[ "$(echo "$O" | sed -n s/^GUARD_UNKNOWN=//p)" = "main.attestation_generation_delay_ms main.operation_start_delay_ms [filter.system_app_contexts]" ]'
chk "check changes nothing" 'grep -q system_app_contexts "$T/cfg/injector.toml"'

O=$(sh "$G" fix)
F="$T/cfg/injector.toml"
chk "fix: ok, and says what went" 'echo "$O" | grep -q "^GUARD_RESULT=ok" && echo "$O" | grep -q "^GUARD_FIXED=main.attestation_generation_delay_ms"'
chk "... the rejected settings are gone" '! grep -q -e system_app_contexts -e engineermode -e delay_ms "$F"'
chk "... scoop, comments and the multi-line deny list stay" 'grep -q "\"com.example.one\"," "$F" && grep -q "# a comment" "$F" && grep -q "# Targets:" "$F" && grep -q "\"com.example.denied\"," "$F" && grep -q "^allow_unknown_package = false" "$F"'
chk "... [main], [filter] and [intercept] keep their documented settings" 'grep -q "^log_level = \"debug\"" "$F" && grep -q "^\[filter\]" "$F" && grep -q "^get_key_entry = true" "$F"'
chk "... a backup is in Tools > Backups (injector.toml.<stamp>)" 'ls "$T/adb/omk_control/backup/" | grep -q "^injector.toml\.20" && grep -q system_app_contexts "$T"/adb/omk_control/backup/injector.toml.*'
chk "... the injector restart is requested" '[ -f "$T/adb/omk/restart.injector" ]'
chk "... and a check afterwards says ok" '[ "$(sh "$G" check | sed -n s/^GUARD_STATE=//p)" = ok ]'
if command -v python3 >/dev/null 2>&1; then
  chk "... the result is valid TOML with only documented settings" 'python3 -c "import tomllib,sys; d=tomllib.load(open(sys.argv[1],\"rb\")); assert sorted(d[\"main\"])==[\"enabled\",\"log_level\"] and \"system_app_contexts\" not in d[\"filter\"]" "$F"'
fi
rm -rf "$T/adb/omk"; O=$(sh "$G" fix)
chk "fix on a clean file: nothing to do, no restart" 'echo "$O" | grep -q "^GUARD_FIXED=$" && [ ! -e "$T/adb/omk/restart.injector" ]'

# a fork may have its own settings: never touched
omk "$FORK"; bad_file
chk "fork: reported as fork" '[ "$(sh "$G" check | sed -n s/^GUARD_STATE=//p)" = fork ]'
sh "$G" fix >/dev/null
chk "fork: its file is left as it is" 'grep -q system_app_contexts "$T/cfg/injector.toml"'

# boot: fixes and leaves a line in guard.log
omk "$OFF"; bad_file
sh "$G" boot >/dev/null
chk "boot: fixed, with a line in guard.log" '! grep -q system_app_contexts "$T/cfg/injector.toml" && grep -q "system_app_contexts" "$T/adb/omk_control/guard.log"'

# going back to a fork: what was removed is kept, and goes back in for the same fork
FS="$T/adb/omk_fork_settings"
FORK2="https://raw.githubusercontent.com/someone/OhMyKeymint-other/main/update.json"
toml_ok() { ! command -v python3 >/dev/null 2>&1 || python3 -c "import tomllib,sys; tomllib.load(open(sys.argv[1],'rb'))" "$1"; }
rm -rf "$FS" "$T/adb/omk_control"
omk "$FORK"; bad_file
O=$(sh "$G" auto)
chk "fork at boot: synced, its own settings remembered, nothing owed" 'echo "$O" | grep -q "^GUARD_RESULT=synced" && grep -q "^PENDING=0" "$FS/info" && grep -q engineermode "$FS/injector.toml" && grep -q system_app_contexts "$T/cfg/injector.toml"'
chk "... only what the original rejects is kept (no scoop, no documented settings)" '! grep -q -e com.example.one -e log_level -e get_key_entry "$FS/injector.toml" && grep -q "^attestation_generation_delay_ms" "$FS/injector.toml"'
omk "$OFF"
sh "$G" auto >/dev/null
chk "switch to the original: removed, kept, owed to the fork" '! grep -q system_app_contexts "$T/cfg/injector.toml" && grep -q "^PENDING=1" "$FS/info" && grep -q engineermode "$FS/injector.toml"'
chk "... check reports the kept settings (3) and from which fork" 'O=$(sh "$G" check); echo "$O" | grep -q "^GUARD_SAVED=3" && echo "$O" | grep -q "^GUARD_PENDING=1" && echo "$O" | grep -q "^GUARD_SAVED_FROM=James Clef 1.3.0"'
chk "... restore is refused with the original OMK" '! sh "$G" restore >/dev/null'
# an app added while on the original stays after going back
sed -i 's/"com.example.two", # a comment/"com.example.two", # a comment\n  "com.example.new",/' "$T/cfg/injector.toml"
omk "$FORK"; rm -rf "$T/adb/omk"
O=$(sh "$G" auto)
F="$T/cfg/injector.toml"
chk "back to the same fork at boot: its settings are back" 'echo "$O" | grep -q "^GUARD_RESTORED=main.attestation_generation_delay_ms main.operation_start_delay_ms filter.system_app_contexts.\"com.oplus.engineermode\"" || echo "$O" | grep -q "^GUARD_RESTORED=main.attestation"'
chk "... values and tables as they were" 'grep -q "^attestation_generation_delay_ms = 0" "$F" && grep -q "^\[filter.system_app_contexts\]" "$F" && grep -q "engineermode_app" "$F"'
chk "... the app added meanwhile stays, nothing doubled" 'grep -q com.example.new "$F" && [ "$(grep -c "^log_level" "$F")" = 1 ] && [ "$(grep -c "^attestation_generation_delay_ms" "$F")" = 1 ]'
chk "... valid TOML, injector restarted, nothing owed" 'toml_ok "$F" && [ -f "$T/adb/omk/restart.injector" ] && grep -q "^PENDING=0" "$FS/info"'
chk "... put back once only: the fork later dropping one stays dropped" 'sed -i "/^operation_start_delay_ms/d" "$F"; sh "$G" auto >/dev/null; ! grep -q operation_start_delay_ms "$F"'
# another fork: not put back by itself; Restore puts it back, Forget deletes it
omk "$OFF"; sh "$G" auto >/dev/null
omk "$FORK2"
O=$(sh "$G" auto)
chk "another fork: not put back by itself, still owed" '! grep -q attestation_generation_delay_ms "$F" && grep -q "^PENDING=1" "$FS/info"'
O=$(sh "$G" restore)
chk "... Restore puts it back" 'echo "$O" | grep -q "^GUARD_RESULT=ok" && grep -q "^attestation_generation_delay_ms" "$F" && toml_ok "$F" && grep -q "^PENDING=0" "$FS/info"'
sh "$G" forget >/dev/null
chk "Forget deletes the kept settings" '[ ! -e "$FS" ] && sh "$G" check | grep -q "^GUARD_SAVED=0"'
# uninstalling the addon: owed settings stay kept (or go back with the same fork); nothing owed: nothing left
omk "$FORK"; bad_file; sh "$G" auto >/dev/null; omk "$OFF"; sh "$G" auto >/dev/null
sh "$G" uninstall
chk "addon removed while on the original: the fork's settings stay kept" 'grep -q "^PENDING=1" "$FS/info"'
omk "$FORK"; sh "$G" uninstall
chk "addon removed while on that fork: put back, nothing left behind" 'grep -q attestation_generation_delay_ms "$F" && [ ! -e "$FS" ]'

rm -rf "$M"
chk "OMK not installed: missing" '[ "$(sh "$G" check | sed -n s/^GUARD_STATE=//p)" = missing ]'

rm -rf "$T"
exit $fail
