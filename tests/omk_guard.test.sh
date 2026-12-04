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

rm -rf "$M"
chk "OMK not installed: missing" '[ "$(sh "$G" check | sed -n s/^GUARD_STATE=//p)" = missing ]'

rm -rf "$T"
exit $fail
