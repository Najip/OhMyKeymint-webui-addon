#!/bin/sh
# Fixture tests for module/keepkeys.sh: one setting in OMK's config.toml is switched off once for each OMK install,
# after that it is the user's own, and nothing else in that file may ever change.
cd "$(dirname "$0")/.."
K="module/keepkeys.sh"
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_CFG="$T/cfg" OMK_TEST_TMP="$T/tmp"
C="$T/cfg/config.toml"; H="$T/adb/omk_control"
res() { sh "$K" "$@" 2>&1 | sed -n 's/^KEEP_[A-Z]*=//p' | head -n 1; }
reset() { rm -rf "$T/adb" "$T/cfg" "$T/tmp"; mkdir -p "$T/cfg"; }

# OMK's own file (version 3), with made-up secrets
config() {  # value of the setting
cat > "$C" <<EOF
# Configuration format. Keep this at 3.
version = 3

[main]
backend = "injector"
log_level = "debug"
force_skip_system_biometric_hat_verification = false
retire_stale_keybox_bound_keys = $1

[crypto]
root_kek_seed = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
kak_seed = "fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210"
shared_secret_seed = "aa\\\\bb  cc"
shared_secret_nonce = "00"

[trust]
os_version = "auto"
verified_boot_state = true
device_locked = true

[device]
brand = "Example"
overrideTelephonyProperties = false
imei = ""
EOF
}
backups() { ls "$H/backup" 2>/dev/null | grep -c '^config\.toml\.'; }

# --- switched on: it is switched off, and that is the only change
reset; config true; cp "$C" "$T/before"; chmod 600 "$C"; ino=$(ls -i "$C" | cut -d' ' -f1)
chk "state: on" '[ "$(res state)" = on ]'
chk "arm leaves the flag" '[ "$(res arm)" = yes ] && [ -f "$H/keepkeys_pending" ]'
chk "apply: switched" '[ "$(res apply install)" = switched ]'
chk "the setting is off now" 'grep -q "^retire_stale_keybox_bound_keys = false$" "$C" && [ "$(res state)" = off ]'
chk "exactly one line differs" '[ "$(diff "$T/before" "$C" | grep -c "^[<>]")" = 2 ]'
chk "every other line is as it was (secrets too)" '[ "$(grep -v retire_stale "$T/before")" = "$(grep -v retire_stale "$C")" ]'
chk "true is still true elsewhere" 'grep -q "^verified_boot_state = true$" "$C" && grep -q "^device_locked = true$" "$C"'
chk "same file, not a new one (owner, mode and label stay)" '[ "$(ls -i "$C" | cut -d" " -f1)" = "$ino" ]'
chk "mode unchanged" '[ "$(ls -l "$C" | cut -c1-10)" = "-rw-------" ]'
chk "one backup, and it is the file as it was" '[ "$(backups)" = 1 ] && cmp -s "$T/before" "$H/backup/$(ls "$H/backup")"'
chk "the flag is gone" '[ ! -f "$H/keepkeys_pending" ]'
chk "nothing left behind next to the config" '[ "$(ls "$T/cfg")" = config.toml ]'
chk "no temp copy left" '[ -z "$(ls -A "$T/tmp" 2>/dev/null)" ]'
chk "a line in the log" 'grep -q "switched retire_stale_keybox_bound_keys off" "$H/guard.log"'

# --- a second run changes nothing
cp "$C" "$T/after"
chk "apply again: off" '[ "$(res apply install)" = off ]'
chk "file untouched, no second backup" 'cmp -s "$T/after" "$C" && [ "$(backups)" = 1 ]'

# --- "apply" is the plain switch: it does it again whenever the setting is on (the first fix below does not)
config true
chk "apply on a setting switched back on: switched" '[ "$(res apply install)" = switched ] && [ "$(res state)" = off ]'

# --- already off: nothing written, flag cleared
reset; config false; cp "$C" "$T/before"; sh "$K" arm >/dev/null
chk "already off" '[ "$(res apply install)" = off ]'
chk "untouched, no backup, flag gone" 'cmp -s "$T/before" "$C" && [ "$(backups)" = 0 ] && [ ! -f "$H/keepkeys_pending" ]'

# --- no config yet (OMK not installed or never started): nothing is created, the flag waits
reset; rmdir "$T/cfg"; sh "$K" arm >/dev/null
chk "no config: noconfig" '[ "$(res apply install)" = noconfig ] && [ "$(res state)" = noconfig ]'
chk "nothing created for OMK" '[ ! -e "$T/cfg" ]'
chk "the flag waits for a later boot" '[ -f "$H/keepkeys_pending" ]'

# --- an older OMK (config version 2, no such setting): nothing is added
reset; config true; grep -v retire_stale "$C" | sed 's/^version = 3/version = 2/' > "$T/v2"; cp "$T/v2" "$C"; sh "$K" arm >/dev/null
chk "older OMK: absent" '[ "$(res apply install)" = absent ]'
chk "nothing added, no backup, flag waits" 'cmp -s "$T/v2" "$C" && [ "$(backups)" = 0 ] && [ -f "$H/keepkeys_pending" ]'
# ... then OMK is updated and writes the setting itself: the next boot switches it
config true
chk "after the OMK update: the boot run switches it" '[ "$(res boot)" = switched ] && [ ! -f "$H/keepkeys_pending" ]'

# --- the first fix: once for each OMK install, then the setting is the user's
first2() { sh "$K" state 2>&1 | sed -n 's/^KEEP_FIRST=//p'; }
by() { sed -n 's/^by=//p' "$H/keepkeys_done" 2>/dev/null; }
seed() { sed "s/^root_kek_seed = .*/root_kek_seed = \"$1\"/" "$C" > "$C.x" && mv "$C.x" "$C"; }   # another OMK install
reset; config true; cp "$C" "$T/before"
chk "first: nothing done yet" '[ "$(first2)" = pending ] && [ ! -e "$H/keepkeys_done" ]'
chk "first: switched" '[ "$(res first install)" = switched ] && [ "$(res state)" = off ]'
chk "first: only that line changed, one backup" '[ "$(diff "$T/before" "$C" | grep -c "^[<>]")" = 2 ] && [ "$(backups)" = 1 ]'
chk "first: remembered as done, by the addon" '[ "$(first2)" = done ] && [ "$(by)" = addon ]'
chk "first: the note holds a fingerprint, never the seed" 'grep -q "^fp=[0-9a-f]\{16\}$" "$H/keepkeys_done" && ! grep -q "0123456789abcdef0123456789abcdef" "$H/keepkeys_done" && [ "$(wc -l < "$H/keepkeys_done")" = 2 ]'
chk "first: the seed is nowhere else either" '! grep -rq "0123456789abcdef0123456789abcdef" "$H" --exclude-dir=backup'
cp "$C" "$T/after"
chk "first again: kept, nothing written" '[ "$(res first boot)" = kept ] && cmp -s "$T/after" "$C" && [ "$(backups)" = 1 ]'
# the user switches it back on (the WebUI writes the file, then says "mine")
config true; cp "$C" "$T/before"
chk "mine: noted as the user's choice" '[ "$(res mine)" = yes ] && [ "$(by)" = user ]'
chk "user switched it on: the boot run keeps it" '[ "$(res first boot)" = kept ] && cmp -s "$T/before" "$C"'
chk "user switched it on: the WebUI opening keeps it" '[ "$(res first webui)" = kept ] && cmp -s "$T/before" "$C"'
chk "user switched it on: an update of the addon keeps it" '[ "$(res first install)" = kept ] && cmp -s "$T/before" "$C" && [ "$(res state)" = on ]'
chk "user switched it on: the old boot name keeps it too" '[ "$(res boot)" = kept ] && cmp -s "$T/before" "$C"'
chk "no extra backup was made for any of that" '[ "$(backups)" = 1 ]'
# edited by hand, without the WebUI: still the user's (same OMK install)
reset; config true; sh "$K" first install >/dev/null; config true; cp "$C" "$T/before"
chk "switched on by hand: kept" '[ "$(res first boot)" = kept ] && cmp -s "$T/before" "$C"'
# OMK changes other lines of its config (an update, the WebUI's own saves): still the same install
sed 's/^log_level = "debug"/log_level = "info"/; s/^kak_seed = .*/kak_seed = "11"/' "$C" > "$C.x" && mv "$C.x" "$C"; cp "$C" "$T/before"
chk "other lines changed: still the same install, kept" '[ "$(res first boot)" = kept ] && cmp -s "$T/before" "$C"'
# OMK wiped and installed again: a new seed, and its default is on again -> the first fix runs once more
seed "9999999999999999999999999999999999999999999999999999999999999999"; cp "$C" "$T/before"
chk "a new OMK install: not done yet" '[ "$(first2)" = pending ]'
chk "a new OMK install: switched once more" '[ "$(res first boot)" = switched ] && [ "$(res state)" = off ] && [ "$(by)" = addon ]'
chk "a new OMK install: only that line changed" '[ "$(diff "$T/before" "$C" | grep -c "^[<>]")" = 2 ]'
config true; seed "9999999999999999999999999999999999999999999999999999999999999999"
chk "and then it is the user's again" '[ "$(res first boot)" = kept ] && [ "$(res state)" = on ]'
# already off when first seen: nothing written, but it counts as seen
reset; config false; cp "$C" "$T/before"
chk "first, already off: off, untouched, noted" '[ "$(res first install)" = off ] && cmp -s "$T/before" "$C" && [ "$(backups)" = 0 ] && [ "$(first2)" = done ]'
config true
chk "switched on after that: kept" '[ "$(res first boot)" = kept ] && [ "$(res state)" = on ]'
# nothing to switch yet: not noted, so it is asked again
reset; rmdir "$T/cfg"
chk "first without OMK: noconfig, nothing created, not noted" '[ "$(res first install)" = noconfig ] && [ ! -e "$T/cfg" ] && [ ! -e "$H/keepkeys_done" ]'
chk "mine without OMK: not noted" '[ "$(res mine)" = no ] && [ ! -e "$H/keepkeys_done" ]'
mkdir -p "$T/cfg"; config true
chk "OMK installed later: the WebUI opening switches it" '[ "$(res first webui)" = switched ] && [ "$(first2)" = done ]'
reset; config true; grep -v retire_stale "$C" | sed 's/^version = 3/version = 2/' > "$T/v2"; cp "$T/v2" "$C"
chk "first on an older OMK: absent, not noted" '[ "$(res first install)" = absent ] && cmp -s "$T/v2" "$C" && [ "$(first2)" = pending ]'
config true
chk "OMK updated, the setting appears: switched at the next boot" '[ "$(res first boot)" = switched ] && [ "$(first2)" = done ]'
reset; printf '[main]\nretire_stale_keybox_bound_keys = True\n[crypto]\nroot_kek_seed = "aa"\n' > "$C"; cp "$C" "$T/before"
chk "first on a form it does not know: odd, untouched, not noted" '[ "$(res first install)" = odd ] && cmp -s "$T/before" "$C" && [ "$(first2)" = pending ]'
# a config without the seed line (not OMK's usual file): the fix still runs, once
reset; printf '[main]\nretire_stale_keybox_bound_keys = true\n' > "$C"
chk "no seed line: switched, noted as fp=none" '[ "$(res first install)" = switched ] && grep -qx "fp=none" "$H/keepkeys_done"'
printf '[main]\nretire_stale_keybox_bound_keys = true\n' > "$C"
chk "no seed line: kept afterwards" '[ "$(res first boot)" = kept ] && [ "$(res state)" = on ]'
# a seed line of another table is not the fingerprint
reset; printf '[main]\nretire_stale_keybox_bound_keys = false\nroot_kek_seed = "zz"\n[other]\nroot_kek_seed = "yy"\n' > "$C"; sh "$K" first install >/dev/null
chk "a seed line outside [crypto] does not count" 'grep -qx "fp=none" "$H/keepkeys_done"'
# a first fix that cannot be written is not noted, so it is tried again
if [ "$(id -u)" != 0 ]; then
  reset; config true; cp "$C" "$T/before"; chmod 400 "$C"
  chk "first on a read-only file: failed, untouched, not noted" '[ "$(res first install)" = failed ] && cmp -s "$T/before" "$C" && [ ! -e "$H/keepkeys_done" ]'
  chmod 600 "$C"
  chk "tried again later: switched" '[ "$(res first boot)" = switched ]'
fi
# a flag left by an older version of this addon is cleared
reset; config true; sh "$K" arm >/dev/null
chk "an old flag is cleared by the first fix" '[ "$(res first boot)" = switched ] && [ ! -f "$H/keepkeys_pending" ]'

# --- only the [main] table counts
one() {  # name, expected result, file text
  reset; printf '%s' "$3" > "$C"; cp "$C" "$T/before"
  r=$(res apply install); want=$2
  chk "$1: $want" '[ "$r" = "$want" ]'
  chk "$1: untouched" 'cmp -s "$T/before" "$C" && [ "$(backups)" = 0 ]'
}
one "same name in another table" absent '[main]
log_level = "debug"

[other]
retire_stale_keybox_bound_keys = true
'
one "before any table" absent 'retire_stale_keybox_bound_keys = true
[main]
log_level = "debug"
'
one "in a sub-table" absent '[main.extra]
retire_stale_keybox_bound_keys = true
'
one "commented out" absent '[main]
# retire_stale_keybox_bound_keys = true
#retire_stale_keybox_bound_keys = true
'
one "a longer name" absent '[main]
retire_stale_keybox_bound_keys_too = true
'
one "twice in the table" odd '[main]
retire_stale_keybox_bound_keys = true
retire_stale_keybox_bound_keys = true
'
one "not a plain true" odd '[main]
retire_stale_keybox_bound_keys = "true"
'
one "capital True" odd '[main]
retire_stale_keybox_bound_keys = True
'
one "no value" odd '[main]
retire_stale_keybox_bound_keys =
'

# --- other ways to write the same line: blanks, a comment, Windows line ends, no last line end
reset; printf '  [main]  # keymint\n\tretire_stale_keybox_bound_keys\t=   true   # delete old keys\n[crypto]\nseed = "true"\n' > "$C"
chk "blanks and a comment: switched" '[ "$(res apply install)" = switched ]'
chk "the blanks and the comment stay" '[ "$(sed -n 2p "$C")" = "$(printf "\tretire_stale_keybox_bound_keys\t=   false   # delete old keys")" ]'
chk "the rest stays" '[ "$(sed -n 1p "$C")" = "  [main]  # keymint" ] && [ "$(sed -n 4p "$C")" = "seed = \"true\"" ]'

reset; printf '[main]\r\nlog_level = "debug"\r\nretire_stale_keybox_bound_keys = true\r\n[crypto]\r\nseed = "x"\r\n' > "$C"
chk "Windows line ends: switched" '[ "$(res apply install)" = switched ]'
chk "the line ends stay" '[ "$(tr -d "\r" < "$C" | wc -c)" = "$(( $(wc -c < "$C") - 5 ))" ] && [ "$(wc -l < "$C")" = 5 ]'
chk "and it reads as off" '[ "$(res state)" = off ]'

reset; printf '[main]\nretire_stale_keybox_bound_keys = true' > "$C"
chk "no last line end: switched" '[ "$(res apply install)" = switched ] && [ "$(res state)" = off ]'

reset; printf '[main]\nretire_stale_keybox_bound_keys=true\n' > "$C"
chk "no blanks around =: switched" '[ "$(res apply install)" = switched ] && grep -q "^retire_stale_keybox_bound_keys=false$" "$C"'

# --- when the file cannot be written, it stays as it was
if [ "$(id -u)" != 0 ]; then
  reset; config true; cp "$C" "$T/before"; chmod 400 "$C"; sh "$K" arm >/dev/null
  chk "read-only file: failed" '[ "$(res apply install)" = failed ]'
  chk "untouched, flag waits" 'cmp -s "$T/before" "$C" && [ -f "$H/keepkeys_pending" ]'
  chmod 600 "$C"
fi

# --- the write itself: the config is never empty while it is written, and a write that fails leaves it as it was
reset; config true; cp "$C" "$T/before"; sh "$K" arm >/dev/null; mkdir -p "$T/bin"; REAL_CAT=$(command -v cat)
# a stand-in for cat that looks at the config at the moment the new text is about to be written
cat > "$T/bin/cat" <<FAKE
#!/bin/sh
case "\$1" in */.keepkeys.tmp)
  if [ ! -f "$T/seen" ]; then
    : > "$T/seen"; [ -s "$C" ] || : > "$T/was_empty"
    [ -f "$T/break_it" ] && exit 1
  fi ;;
esac
exec $REAL_CAT "\$@"
FAKE
chmod +x "$T/bin/cat"
r=$(PATH="$T/bin:$PATH" sh "$K" apply install 2>&1 | sed -n 's/^KEEP_RESULT=//p')
chk "written: switched" '[ "$r" = switched ] && [ -f "$T/seen" ] && [ "$(res state)" = off ]'
chk "the config was not emptied before the write" '[ ! -f "$T/was_empty" ]'
config true; cp "$C" "$T/before"; sh "$K" arm >/dev/null; rm -f "$T/seen"; : > "$T/break_it"
r=$(PATH="$T/bin:$PATH" sh "$K" apply install 2>&1 | sed -n 's/^KEEP_RESULT=//p')
chk "a write that fails: failed" '[ "$r" = failed ] && [ -f "$T/seen" ]'
chk "the file is exactly as it was" 'cmp -s "$T/before" "$C"'
chk "the flag waits, no temp copy left" '[ -f "$H/keepkeys_pending" ] && [ -z "$(ls -A "$T/tmp" 2>/dev/null)" ]'

# --- the installer step: it says so when it switched the setting, and stays quiet otherwise
sed -n '/^# Keep app logins across a keybox change/,/^# Apply the keystore injector choice/p' module/customize.sh > "$T/step.sh"
run_step() { ( ui_print() { echo "$1"; }; dlog() { :; }; MODPATH=module; . "$T/step.sh" ) 2>&1; }
chk "the installer has the step" 'grep -q "keepkeys.sh\" first install" "$T/step.sh"'
reset; config true; out=$(run_step)
chk "installer: switched, and said so" 'echo "$out" | grep -q "Key retirement switched off" && echo "$out" | grep -q "Settings tab" && [ "$(res state)" = off ]'
out=$(run_step)
chk "installer again: quiet, still off, no flag left" '[ -z "$out" ] && [ "$(res state)" = off ] && [ ! -f "$H/keepkeys_pending" ]'
config true; cp "$C" "$T/before"; out=$(run_step)
chk "an update after the user switched it on: quiet, and it stays on" '[ -z "$out" ] && cmp -s "$T/before" "$C"'
reset; rmdir "$T/cfg"; out=$(run_step)
chk "installer before OMK is there: quiet, nothing created" '[ -z "$out" ] && [ ! -e "$T/cfg" ] && [ ! -e "$H/keepkeys_done" ]'
# ... OMK starts for the first time and writes its config with the default: the boot script switches it
mkdir -p "$T/cfg"; config true
sed -n '/keepkeys.sh/p' module/service.sh | grep -v '^ *#' > "$T/boot.sh"
( MODDIR=module; . "$T/boot.sh" ) >/dev/null 2>&1
chk "the boot script asks for the first fix" 'grep -q "keepkeys.sh\" first boot" "$T/boot.sh"'
chk "first boot with OMK: switched by the boot script" '[ "$(res state)" = off ] && [ ! -f "$H/keepkeys_pending" ]'
config true; ( MODDIR=module; . "$T/boot.sh" ) >/dev/null 2>&1
chk "later boots leave the user's choice alone" '[ "$(res state)" = on ]'

# --- taking back what the retired patched Hide StrongBox method may have switched on
sed -n '/^# The earlier way of hiding StrongBox/,/^# Apply the keystore injector choice/p' module/customize.sh > "$T/undo.sh"
run_undo() { ( ui_print() { echo "$1"; }; dlog() { :; }; MODPATH=${1:-module}; ADB="$T/adb"; . "$T/undo.sh" ) 2>&1; }
chk "the installer has the step" 'grep -q "KK_KEY=mask_strongbox_feature" "$T/undo.sh"'
OV="$T/adb/modules/sbhide_test"
# the option as that build wrote it (a line right under [main]), and its helper module installed
reset; config false; sed 's/^\[main\]$/[main]\nmask_strongbox_feature = true/' "$C" > "$C.x" && mv "$C.x" "$C"; cp "$C" "$T/before"
mkdir -p "$OV"; echo "id=sbhide_test" > "$OV/module.prop"
out=$(run_undo)
chk "undo: said so" 'echo "$out" | grep -q "Hide StrongBox" && echo "$out" | grep -q "Reboot once"'
chk "undo: the option is false, and only that line changed" 'grep -q "^mask_strongbox_feature = false$" "$C" && [ "$(diff "$T/before" "$C" | grep -c "^[<>]")" = 2 ]'
chk "undo: the other setting was left alone" 'grep -q "^retire_stale_keybox_bound_keys = false$" "$C"'
chk "undo: the helper module is marked for removal, not deleted" '[ -e "$OV/remove" ] && [ -f "$OV/module.prop" ]'
chk "undo: a backup of the config was kept" '[ "$(backups)" = 1 ]'
chk "undo: the other flag was not touched" '[ ! -f "$H/keepkeys_pending" ] && [ ! -f "$H/sbclean_pending" ]'
cp "$C" "$T/after"; out=$(run_undo)
chk "undo again: quiet, nothing changes" '[ -z "$out" ] && cmp -s "$T/after" "$C" && [ "$(backups)" = 1 ]'
# only the option, no module (the state seen on a phone): still taken back
reset; config true; sed 's/^\[main\]$/[main]\nmask_strongbox_feature = true/' "$C" > "$C.x" && mv "$C.x" "$C"; sh "$K" arm >/dev/null
out=$(run_undo)
chk "undo, option only: switched off, and said so" 'echo "$out" | grep -q "Hide StrongBox" && grep -q "^mask_strongbox_feature = false$" "$C"'
chk "undo, option only: key retirement and its flag are a separate matter" 'grep -q "^retire_stale_keybox_bound_keys = true$" "$C" && [ -f "$H/keepkeys_pending" ]'
# a phone that never had it: nothing happens
reset; config true; cp "$C" "$T/before"; out=$(run_undo)
chk "never had it: quiet and untouched" '[ -z "$out" ] && cmp -s "$T/before" "$C" && [ "$(backups)" = 0 ] && [ ! -e "$T/adb/modules" ]'
# the retired flag is taken back on every build now; the new companion feature does not use it
reset; config false; sed 's/^\[main\]$/[main]\nmask_strongbox_feature = true/' "$C" > "$C.x" && mv "$C.x" "$C"
mkdir -p "$OV" "$T/withsb"; echo "id=sbhide_test" > "$OV/module.prop"; cp module/keepkeys.sh "$T/withsb/"; : > "$T/withsb/strongbox.sh"
out=$(run_undo "$T/withsb")
chk "even with the new feature present: the retired flag is still taken back" 'echo "$out" | grep -q "Hide StrongBox" && grep -q "^mask_strongbox_feature = false$" "$C" && [ -e "$OV/remove" ]'

chk "usage" 'sh "$K" nonsense >/dev/null 2>&1; [ $? = 2 ]'
rm -rf "$T"
exit $fail
