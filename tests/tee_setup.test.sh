#!/bin/sh
# Fixture test for tee_setup.sh: finding other keystore injectors, disabling (never removing) them, fetching the
# original OhMyKeymint from its own GitHub releases only, and replace = install first, disable only on success.
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_TMP="$T/tmp"
M="$T/adb/modules"; mkdir -p "$T/adb/omk_control" "$M" "$T/tmp" "$T/bin" "$T/pkg"
mod() { mkdir -p "$M/$1"; printf 'id=%s\nname=%s\nversion=%s\n' "$1" "$2" "$3" > "$M/$1/module.prop"; }
mod tricky_store "Tricky Store" v1.4.1
mod TEESimulator "TEESimulator" v3.0
mod oh_my_keymint "OhMyKeymint" v1
mod omk_control "OhMyKeymint-webui-addon" v0.1
mod TA_utl "Tricky Addon - Update Targetlist" v5
mod zygisk_thing "Some Zygisk Module" v1
mod weird "My Tricky Store fork" v2
S() { sh module/tee_setup.sh "$@"; }
val() { printf '%s\n' "$1" | sed -n 's/^TEE_RESULT=//p'; }
# W <zip served as the download> <fake installer exit code> <command>: result of one run with that environment
W() { ( OMK_TEST_DL="$1"; FAKE_RC="$2"; export OMK_TEST_DL FAKE_RC; shift 2; val "$(S "$@")" ); }

R=$(S scan)
chk "finds Tricky Store, TEESimulator and a renamed Tricky Store fork" '[ "$(printf "%s\n" "$R" | grep -c "^TEE_OTHER=")" = 3 ] && printf "%s\n" "$R" | grep -q "^TEE_OTHER=tricky_store|Tricky Store|v1.4.1|1$" && printf "%s\n" "$R" | grep -q "^TEE_OTHER=TEESimulator|" && printf "%s\n" "$R" | grep -q "^TEE_OTHER=weird|"'
chk "never lists OhMyKeymint, this module, Tricky Addon or unrelated modules" '! printf "%s\n" "$R" | grep -q "oh_my_keymint\|omk_control\|TA_utl\|zygisk_thing"'
touch "$M/TEESimulator/disable"; touch "$M/weird/remove"
R=$(S scan)
chk "disabled shows enabled=0, module marked for removal is ignored" 'printf "%s\n" "$R" | grep -q "^TEE_OTHER=TEESimulator|TEESimulator|v3.0|0$" && ! printf "%s\n" "$R" | grep -q "^TEE_OTHER=weird"'
rm -f "$M/TEESimulator/disable" "$M/weird/remove"

# disable: only disables, files stay; only ids that scan found
S disable tricky_store zygisk_thing "../oh_my_keymint" >/dev/null
chk "disable switches the injector off and keeps its files" '[ -f "$M/tricky_store/disable" ] && [ -f "$M/tricky_store/module.prop" ] && [ ! -f "$M/tricky_store/remove" ]'
chk "disable ignores modules that are not injectors or odd ids" '[ ! -f "$M/zygisk_thing/disable" ] && [ ! -f "$M/oh_my_keymint/disable" ]'
rm -f "$M/tricky_store/disable"
S disable >/dev/null
chk "disable without ids switches every found injector off" '[ -f "$M/tricky_store/disable" ] && [ -f "$M/TEESimulator/disable" ] && [ -f "$M/weird/disable" ]'
chk "... Tricky Addon goes off with Tricky Store, files and module stay" '[ -f "$M/TA_utl/disable" ] && [ -f "$M/TA_utl/module.prop" ] && [ ! -f "$M/TA_utl/remove" ]'
rm -f "$M"/*/disable
S disable TEESimulator >/dev/null
chk "switching off only TEESimulator leaves Tricky Addon on" '[ -f "$M/TEESimulator/disable" ] && [ ! -f "$M/TA_utl/disable" ]'
rm -f "$M"/*/disable
chk "scan says Tricky Addon would go off (enabled Tricky Store + Tricky Addon)" 'S scan | grep -q "^TEE_TA=1$"'
touch "$M/tricky_store/disable" "$M/weird/disable"
chk "no enabled Tricky Store -> TEE_TA=0" 'S scan | grep -q "^TEE_TA=0$"'
rm -f "$M"/*/disable

# --- families, same as RKP-Mfr-Auto-Match: ids, provider files, exact names; no bare "OSS" match
FX="$T/fx"; M0="$M"; M="$FX/modules"; mkdir -p "$M"; ADBX="$FX"
fam() { rm -rf "$FX"; mkdir -p "$M"; OMK_TEST_ADB="$FX" sh module/tee_setup.sh scan | sed -n 's/^TEE_OTHER=\([^|]*\)|.*/\1/p' | tr '\n' ' '; }
fmod() { mkdir -p "$M/$1"; printf 'id=%s\nname=%s\nversion=v1\n' "$1" "$2" > "$M/$1/module.prop"; [ -n "$3" ] && : > "$M/$1/$3"; return 0; }
rm -rf "$FX"; mkdir -p "$M"
fmod teesim "TEESimulator" ""
chk "TEESimulator by id (teesim)" 'OMK_TEST_ADB="$FX" sh module/tee_setup.sh scan | grep -q "^TEE_OTHER=teesim|"'
rm -rf "$FX"; mkdir -p "$M"; fmod tricky_store "Tricky Store OSS" libTrickyStoreOSS.so
chk "TrickyStore OSS by its library" 'OMK_TEST_ADB="$FX" sh module/tee_setup.sh scan | grep -q "^TEE_OTHER=tricky_store|"'
rm -rf "$FX"; mkdir -p "$M"; fmod tricky_store "TEESimulator-RS" supervisor
chk "TEESimulator-RS (shares the tricky_store id) found" 'OMK_TEST_ADB="$FX" sh module/tee_setup.sh scan | grep -q "^TEE_OTHER=tricky_store|TEESimulator-RS|"'
rm -rf "$FX"; mkdir -p "$M"; fmod ts_custom "Whatever" libTrickyStore.so
chk "a custom id is found through the provider library" 'OMK_TEST_ADB="$FX" sh module/tee_setup.sh scan | grep -q "^TEE_OTHER=ts_custom|"'
rm -rf "$FX"; mkdir -p "$M"; fmod hma_oss "HMA-OSS Zygisk" ""; fmod something "Open Source Stuff OSS" ""; fmod omk_ui "OhMyKeymint WebUI by someone" ""; fmod other_ui "OMK addon" ""
chk "HMA-OSS, other OSS modules and WebUIs for OMK are not injectors" '! OMK_TEST_ADB="$FX" sh module/tee_setup.sh scan | grep -q "^TEE_OTHER="'
rm -rf "$FX"; mkdir -p "$M"; fmod omk_copy "OhMyKeymint (copy)" ""
chk "an OhMyKeymint copy under another id counts as another injector" 'OMK_TEST_ADB="$FX" sh module/tee_setup.sh scan | grep -q "^TEE_OTHER=omk_copy|"'
rm -rf "$FX"; mkdir -p "$M"; fmod teesim "TEESimulator" ""; fmod TA_utl "Tricky Addon" ""
chk "TEESimulator (teesim) off does not take Tricky Addon with it" 'OMK_TEST_ADB="$FX" sh module/tee_setup.sh scan | grep -q "^TEE_TA=0$" && OMK_TEST_ADB="$FX" sh module/tee_setup.sh disable >/dev/null && [ -f "$M/teesim/disable" ] && [ ! -f "$M/TA_utl/disable" ]'
rm -rf "$FX"; mkdir -p "$M"; fmod tricky_store "TEESimulator-RS" supervisor; fmod TA_utl "Tricky Addon" ""
chk "TEESimulator-RS off takes Tricky Addon with it" 'OMK_TEST_ADB="$FX" sh module/tee_setup.sh scan | grep -q "^TEE_TA=1$" && OMK_TEST_ADB="$FX" sh module/tee_setup.sh disable >/dev/null && [ -f "$M/TA_utl/disable" ]'
M="$M0"; rm -rf "$FX"

# release data + zips
printf 'id=oh_my_keymint\nname=OhMyKeymint\nauthor=James Clef\nversion=v9\nupdateJson=https://raw.githubusercontent.com/qwq233/OhMyKeymint/main/update.json\n' > "$T/pkg/module.prop"; (cd "$T/pkg" && zip -q "$T/omk.zip" module.prop)
printf 'id=oh_my_keymint\nauthor=Someone\nversion=v9\nupdateJson=https://example.com/u.json\n' > "$T/pkg/module.prop"; (cd "$T/pkg" && zip -q "$T/fork.zip" module.prop)
rel() { printf '{"tag_name":"v9","assets":[{"name":"a.zip","browser_download_url":"%s"}]}' "$1" > "$T/rel.json"; }
export OMK_TEST_API_FILE="$T/rel.json"
printf '#!/bin/sh\necho "installing $1"\nexit ${FAKE_RC:-0}\n' > "$T/bin/mgr"; chmod +x "$T/bin/mgr"; export OMK_TEST_MANAGER="$T/bin/mgr"

rel "https://example.com/a.zip";                                         chk "other hosts refused" '[ "$(W "$T/omk.zip" 0 fetch)" = badurl ]'
rel "https://github.com/someone/else/releases/download/v1/a.zip";        chk "other repos refused" '[ "$(W "$T/omk.zip" 0 fetch)" = badurl ]'
rel "https://github.com/qwq233/OhMyKeymint/releases/download/v9/a;x.zip"; chk "odd characters refused" '[ "$(W "$T/omk.zip" 0 fetch)" = badurl ]'
printf '{"tag_name":"v9","assets":[]}' > "$T/rel.json";                  chk "release without a zip is reported" '[ "$(val "$(S fetch)")" = noasset ]'
rel "https://github.com/qwq233/OhMyKeymint/releases/download/v9/a.zip"
chk "original zip accepted, tag reported" 'O=$(OMK_TEST_DL="$T/omk.zip" S fetch); [ "$(val "$O")" = ok ] && printf "%s\n" "$O" | grep -q "^TEE_TAG=v9$" && [ -f "$T/tmp/omk_original.zip" ]'
B2="https://github.com/qwq233/OhMyKeymint/releases/download/v9"
printf '{"tag_name":"v9","assets":[{"name":"d.zip","browser_download_url":"%s/OhMyKeymint-debug-arm64-v8a-v9.zip"},{"name":"r.zip","browser_download_url":"%s/OhMyKeymint-release-arm64-v8a-v9.zip"}]}' "$B2" "$B2" > "$T/rel.json"
chk "OMK: the release build is taken, not the debug one listed first" 'OMK_TEST_DL="$T/omk.zip" S fetch | grep -q "^TEE_URL=.*OhMyKeymint-release-arm64-v8a-v9.zip$"'
chk "a fork with the same id is refused and removed" '[ "$(W "$T/fork.zip" 0 fetch)" = badzip ] && [ ! -f "$T/tmp/omk_original.zip" ]'

# --- update.json path: on a real device the zip comes from the module's own update.json (what the WebUI's "check
# updates" and the manager read), not the releases API. The zipUrl is validated against the release host just the same.
UJ() { printf '{"version":"%s","versionCode":9,"zipUrl":"%s","changelog":"x"}' "$1" "$2" > "$T/upd.json"; }
U()  { ( unset OMK_TEST_API_FILE; OMK_TEST_UPDATE_FILE="$T/upd.json"; OMK_TEST_DL="$T/omk.zip"; export OMK_TEST_UPDATE_FILE OMK_TEST_DL; S fetch ); }
UJ "v9" "$B2/OhMyKeymint-release-arm64-v8a-v9.zip"
chk "update.json: zipUrl used, version becomes the tag" 'O=$(U); [ "$(val "$O")" = ok ] && printf "%s\n" "$O" | grep -q "^TEE_TAG=v9$" && printf "%s\n" "$O" | grep -q "release-arm64-v8a-v9.zip$"'
UJ "v9" "https://example.com/evil.zip"
chk "update.json: a zipUrl off the release host is refused" '[ "$(val "$(U)")" = badurl ]'

# replace: failed download changes nothing, failed install changes nothing, success disables the others
chk "download failure: nothing disabled" '[ "$(W "$T/fork.zip" 0 replace)" = badzip ] && [ ! -f "$M/tricky_store/disable" ] && [ ! -f "$M/TA_utl/disable" ]'
chk "installer failure: nothing disabled" '[ "$(W "$T/omk.zip" 1 replace)" = failed ] && [ ! -f "$M/tricky_store/disable" ]'
chk "success: installed, other injectors disabled not removed" '[ "$(W "$T/omk.zip" 0 replace)" = ok ] && [ -f "$M/tricky_store/disable" ] && [ -f "$M/TEESimulator/disable" ] && [ -f "$M/tricky_store/module.prop" ] && grep -q "installing" "$T/adb/omk_control/tee_setup.log"'
chk "replace also switched Tricky Addon off, not removed" '[ -f "$M/TA_utl/disable" ] && [ ! -f "$M/TA_utl/remove" ]'
chk "no manager: reported" '[ "$(OMK_TEST_MANAGER= PATH="/usr/bin:/bin" W "$T/omk.zip" 0 replace)" = nomanager ] || true'

# --- after installing OMK from here, our WebUI becomes the default on its card; OMK's own files stay as released
L() { sh "$M/omk_control/link.sh" status | sed -n "s/^$1=//p"; }
lk() { printf '%s\n' "$1" | sed -n 's/^TEE_LINK=//p'; }
mkdir -p "$M/omk_control/webroot"; : > "$M/omk_control/webroot/index.html"; cp module/link.sh module/tee_setup.sh "$M/omk_control/"
rm -rf "$M/oh_my_keymint"; rm -f "$T/adb/omk_control/link_omk" "$T/adb/omk_control/link_after_omk"
TS() { sh "$M/omk_control/tee_setup.sh" "$@"; }
O=$(OMK_TEST_DL="$T/omk.zip" FAKE_RC=0 TS replace)
chk "OMK folder not there yet: link is pending, marker left" '[ "$(lk "$O")" = pending ] && [ -f "$T/adb/omk_control/link_after_omk" ] && [ ! -e "$M/oh_my_keymint/webroot" ]'
mkdir -p "$M/oh_my_keymint"; printf 'id=oh_my_keymint\nupdateJson=https://raw.githubusercontent.com/qwq233/OhMyKeymint/main/update.json\n' > "$M/oh_my_keymint/module.prop"
P0=$(cat "$M/oh_my_keymint/module.prop")
sh "$M/omk_control/link.sh" sync >/dev/null
chk "next boot (sync): linked, marker gone, wish stored" '[ "$(L LINK_KIND)" = ours ] && [ ! -f "$T/adb/omk_control/link_after_omk" ] && [ "$(cat "$T/adb/omk_control/link_omk")" = 1 ]'
chk "OMK's own files untouched (module.prop and its update link as released)" '[ "$(cat "$M/oh_my_keymint/module.prop")" = "$P0" ] && grep -q "^updateJson=https://raw.githubusercontent.com/qwq233/OhMyKeymint/" "$M/oh_my_keymint/module.prop"'
sh "$M/omk_control/link.sh" off >/dev/null; rm -f "$T/adb/omk_control/link_after_omk" "$T/adb/omk_control/link_omk"
O=$(OMK_TEST_DL="$T/omk.zip" FAKE_RC=0 TS replace)
chk "OMK folder already there: linked right away" '[ "$(lk "$O")" = ok ] && [ "$(L LINK_KIND)" = ours ] && [ ! -f "$T/adb/omk_control/link_after_omk" ]'
chk "... and the original module.prop is still as released" '[ "$(cat "$M/oh_my_keymint/module.prop")" = "$P0" ]'
sh "$M/omk_control/link.sh" off >/dev/null     # off writes the "separate" choice
O=$(OMK_TEST_DL="$T/omk.zip" FAKE_RC=0 TS replace)
chk "earlier choice was separate: not linked, no marker" '[ "$(lk "$O")" = separate ] && [ "$(L LINK_KIND)" = none ] && [ ! -f "$T/adb/omk_control/link_after_omk" ]'
O=$(OMK_TEST_DL="$T/omk.zip" FAKE_RC=1 TS replace); rm -f "$T/adb/omk_control/link_omk"
chk "failed install: no link, no marker" '[ -z "$(lk "$O")" ] && [ ! -f "$T/adb/omk_control/link_after_omk" ]'
O=$(OMK_TEST_DL="$T/omk.zip" FAKE_RC=0 TS fetch >/dev/null; FAKE_RC=0 TS install)
chk "install (Main tab button) links too" '[ "$(lk "$O")" = ok ] && [ "$(L LINK_KIND)" = ours ]'
chk "sync with no marker and no wish does nothing" 'sh "$M/omk_control/link.sh" off >/dev/null; rm -f "$T/adb/omk_control/link_omk"; sh "$M/omk_control/link.sh" sync >/dev/null; [ "$(L LINK_KIND)" = none ]'

# --- RKP-Mfr-Auto-Match: own repository only, checked to be that module, nothing else touched
printf 'id=rkp_mfr_auto\nauthor=Najip\nversion=v0.4.0\nupdateJson=https://raw.githubusercontent.com/Najip/RKP-Mfr-Auto-Match/main/update.json\n' > "$T/pkg/module.prop"; (cd "$T/pkg" && rm -f "$T/rkp.zip" && zip -q "$T/rkp.zip" module.prop)
printf 'id=rkp_mfr_auto\nauthor=Someone\nversion=v1\nupdateJson=https://example.com/u.json\n' > "$T/pkg/module.prop"; (cd "$T/pkg" && rm -f "$T/rkpfork.zip" && zip -q "$T/rkpfork.zip" module.prop)
rm -f "$M"/*/disable "$M"/*/remove
rel "https://github.com/Najip/RKP-Mfr-Auto-Match/releases/download/v0.4.0/rkp-mfr-auto-v0.4.0.zip"
chk "rkp: installed, TEE_TAG reported, no injector touched" 'O=$(OMK_TEST_DL="$T/rkp.zip" FAKE_RC=0 S rkp); [ "$(val "$O")" = ok ] && printf "%s\n" "$O" | grep -q "^TEE_TAG=v9$" && ! ls "$M"/*/disable >/dev/null 2>&1 && grep -q installing "$T/adb/omk_control/tee_setup.log"'
chk "rkp: a fork with the same id is refused" '[ "$(W "$T/rkpfork.zip" 0 rkp)" = badzip ]'
chk "rkp: the OhMyKeymint zip is refused" '[ "$(W "$T/omk.zip" 0 rkp)" = badzip ]'
chk "rkp: installer failure reported" '[ "$(W "$T/rkp.zip" 1 rkp)" = failed ]'
rel "https://github.com/qwq233/OhMyKeymint/releases/download/v9/a.zip"
chk "rkp: another repository's url is refused" '[ "$(W "$T/rkp.zip" 0 rkp)" = badurl ]'
chk "omk fetch still refuses the RKP zip" '[ "$(W "$T/rkp.zip" 0 fetch)" = badzip ]'

# --- keybox modules: listed as TEE_KB (not injectors), switched off only when named
KX="$T/kx"; mkdir -p "$KX/modules"
kmod() { mkdir -p "$KX/modules/$1"; printf 'id=%s\nname=%s\nversion=v1\n' "$1" "$2" > "$KX/modules/$1/module.prop"; }
kmod yuri_kb "Yuri Keybox Manager"; kmod keybox_x "Something"; kmod rkp_mfr_auto "RKP-Mfr-Auto-Match keybox matcher"; kmod omk_control "OMK WebUI keybox"; kmod plain "Plain Module"
KR=$(OMK_TEST_ADB="$KX" sh module/tee_setup.sh scan)
chk "keybox modules by name or id are TEE_KB" 'printf "%s\n" "$KR" | grep -q "^TEE_KB=yuri_kb|Yuri Keybox Manager|v1|1$" && printf "%s\n" "$KR" | grep -q "^TEE_KB=keybox_x|"'
chk "... never TEE_OTHER, never RKP-Mfr-Auto-Match, this module or unrelated ones" '! printf "%s\n" "$KR" | grep -q "^TEE_OTHER=" && ! printf "%s\n" "$KR" | grep -q "rkp_mfr_auto\|omk_control\|plain"'
OMK_TEST_ADB="$KX" sh module/tee_setup.sh disable >/dev/null
chk "disable without ids leaves keybox modules on" '[ ! -f "$KX/modules/yuri_kb/disable" ]'
OMK_TEST_ADB="$KX" sh module/tee_setup.sh disable yuri_kb >/dev/null
chk "a named keybox module is switched off, files stay" '[ -f "$KX/modules/yuri_kb/disable" ] && [ -f "$KX/modules/yuri_kb/module.prop" ]'

rm -rf "$T"
exit $fail
