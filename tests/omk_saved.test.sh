#!/bin/sh
# Fixture tests for module/omk_saved.sh: a saved copy of OMK's settings, for after OMK's uninstall wiped its folder
cd "$(dirname "$0")/.."
S="module/omk_saved.sh"
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
OFF="https://raw.githubusercontent.com/qwq233/OhMyKeymint/changelog/update.json"
FORK="https://raw.githubusercontent.com/ITxiao6666/OhMyKeymint/changelog/update.json"
T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg"
M="$T/adb/modules/oh_my_keymint"; C="$T/cfg"; SV="$T/adb/omk_saved"
omk() { mkdir -p "$M"; printf 'id=oh_my_keymint\nname=Oh My Keymint\nversion=%s\nauthor=%s\nupdateJson=%s\n' "$3" "$2" "$1" > "$M/module.prop"
        printf 'version = 1\nscoop = []\n\n[main]\nenabled = true\n' > "$M/injector.toml"; }
# what OMK's post-fs-data and first start leave after a fresh install: its default app list, new seeds, its demo keybox
fresh() { rm -rf "$C"; mkdir -p "$C"; cp "$M/injector.toml" "$C/injector.toml"; printf '[trust]\nseed = "NEW"\n' > "$C/config.toml"; echo "<Keybox demo>" > "$C/keybox.xml"; }
mine() {
  mkdir -p "$C"
  printf 'version = 1\nscoop = [\n  "com.example.bank",\n]\n\n[main]\nenabled = true\n' > "$C/injector.toml"
  printf '[trust]\nseed = "MINE"\n' > "$C/config.toml"
  echo "<Keybox mine>" > "$C/keybox.xml"; echo "<Keybox sb>" > "$C/keybox_strongbox.xml"
}
st() { sh "$S" check | sed -n "s/^$1=//p"; }

omk "$OFF" "James Clef" 1.3.0; mine
chk "nothing saved yet: none" '[ "$(st SAVED_STATE)" = none ]'
sh "$S" snapshot >/dev/null
chk "snapshot: the four files, root-only, and the marker in OMK's folder" '[ -f "$SV/original/config.toml" ] && [ -f "$SV/original/keybox_strongbox.xml" ] && [ -f "$C/.omk_control_seen" ] && [ "$(stat -c %a "$SV")" = 700 ] && [ "$(stat -c %a "$SV/original/keybox.xml")" = 600 ]'
chk "... check: ok, from the original" '[ "$(st SAVED_STATE)" = ok ] && [ "$(st SAVED_FROM)" = "James Clef 1.3.0" ] && [ "$(st SAVED_OTHER)" = 0 ]'

# OMK uninstalled (its uninstall.sh deletes the folder) and installed again
fresh
chk "folder wiped: reset, all four parts offered" '[ "$(st SAVED_STATE)" = reset ] && [ "$(st SAVED_PARTS)" = "app-list settings keybox strongbox" ]'
O=$(sh "$S" snapshot)
chk "... a boot snapshot does not overwrite the copy with the wiped files" 'echo "$O" | grep -q "^SAVED_RESULT=wiped" && grep -q MINE "$SV/original/config.toml"'
O=$(sh "$S" restore)
chk "restore: everything back" 'echo "$O" | grep -q "^SAVED_RESULT=ok" && grep -q MINE "$C/config.toml" && grep -q com.example.bank "$C/injector.toml" && grep -q mine "$C/keybox.xml" && grep -q sb "$C/keybox_strongbox.xml"'
chk "... the wiped files are backed up, OMK restart requested, ok again" 'ls "$T/adb/omk_control/backup" | grep -q "^config.toml\.20" && [ -f "$T/adb/omk/restart.all" ] && [ "$(st SAVED_STATE)" = ok ]'

# Keep current: the wiped state is what the user wants
fresh
sh "$S" snapshot force >/dev/null
chk "keep current: the current files become the copy, no reset" 'grep -q NEW "$SV/original/config.toml" && [ "$(st SAVED_STATE)" = ok ]'

# the original OMK with fork leftovers in its app list: not saved until the guard cleaned it
mine; printf '[main]\nattestation_generation_delay_ms = 0\n' >> "$C/injector.toml"
O=$(sh "$S" snapshot)
chk "original OMK rejecting its file: not saved" 'echo "$O" | grep -q "^SAVED_RESULT=notclean"'

# a fork's copy restored onto the original: no rejected settings, no config with settings the original lacks
sh "$S" forget >/dev/null
chk "forget: nothing saved" '[ ! -e "$SV" ] && [ "$(st SAVED_STATE)" = none ]'
omk "$FORK" ITxiao6666 1.3.0-6666; mine
printf '\n[filter.system_app_contexts]\n"com.oplus.engineermode" = "u:r:engineermode_app:s0"\n' >> "$C/injector.toml"
printf 'fork_only = 1\n' >> "$C/config.toml"
sh "$S" snapshot >/dev/null
chk "fork: its own copy" '[ -n "$(ls -d "$SV"/fork-* 2>/dev/null)" ] && grep -q system_app_contexts "$SV"/fork-*/injector.toml'
omk "$OFF" "James Clef" 1.3.0; fresh
chk "original on a wiped folder, only the fork's copy: offered without its settings file" '[ "$(st SAVED_STATE)" = reset ] && [ "$(st SAVED_OTHER)" = 1 ] && [ "$(st SAVED_PARTS)" = "app-list keybox strongbox" ]'
sh "$S" restore >/dev/null
chk "... app list back without the fork's own table, keyboxes back, new config kept" 'grep -q com.example.bank "$C/injector.toml" && ! grep -q system_app_contexts "$C/injector.toml" && grep -q mine "$C/keybox.xml" && grep -q NEW "$C/config.toml"'
if command -v python3 >/dev/null 2>&1; then
  chk "... the app list is valid TOML" 'python3 -c "import tomllib,sys; tomllib.load(open(sys.argv[1],\"rb\"))" "$C/injector.toml"'
fi
chk "... the fork's copy is still kept for that fork" 'grep -q system_app_contexts "$SV"/fork-*/injector.toml'

rm -rf "$M"
chk "OMK not installed: na" '[ "$(st SAVED_STATE)" = na ]'
rm -rf "$T"
exit $fail
