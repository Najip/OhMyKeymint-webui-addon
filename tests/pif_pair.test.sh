#!/bin/sh
# Fixture test for keeping two Play Integrity providers side by side (pif_pick.sh, pif_check.sh and the provider install
# in selfupdate.sh). The stand-in manager and boot below follow the real ones:
#   installer:  stages into modules_update/<id>, runs customize.sh, then takes the remove and disable markers off the
#               live module and copies the new module.prop there (KernelSU's and Magisk's installer.sh)
#   boot:       staged modules in place, modules marked "remove" deleted, post-fs-data scripts, services. Magisk looks
#               for "remove" markers once more right after the post-fs-data scripts.
#   Play Integrity Fork (id playintegrityfork): its installer and its post-fs-data.sh mark the module id
#               playintegrityfix for removal (its common_setup.sh). PIF Inject uses that id.
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
R() { PATH="$T/bin:$PATH" sh module/selfupdate.sh "$@"; }
val() { printf '%s\n' "$1" | sed -n 's/^UPD_RESULT=//p'; }
has() { printf '%s\n' "$1" | grep -qx "$2"; }
st() { sh module/pif_check.sh; }
modline() { st | grep "^PIF_MOD=$1|"; }

inject() {  # dir version versionCode native
  mkdir -p "$1/zygisk"; printf 'id=playintegrityfix\nname=Play Integrity Fix [INJECT]\nversion=%s\nversionCode=%s\nauthor=chiteroman, KOWX712\nupdateJson=https://fastly.jsdelivr.net/gh/KOWX712/playintegrityfix@inject_s/update.json\n' "$2" "$3" > "$1/module.prop"
  printf '%s' "$4" > "$1/zygisk/arm64-v8a.so"; echo "dex $2" > "$1/classes.dex"; echo 'echo fetched' > "$1/action.sh"
}
fork() {  # dir version versionCode native
  mkdir -p "$1/zygisk"; printf 'id=playintegrityfork\nname=Play Integrity Fork\nversion=%s\nversionCode=%s\nauthor=osm0sis & chiteroman @ xda-developers\nupdateJson=https://github.com/Najip-dev/PlayIntegrityFork/releases/download/Canary/update.json\n' "$2" "$3" > "$1/module.prop"
  printf '%s' "$4" > "$1/zygisk/arm64-v8a.so"; echo "dex $2" > "$1/classes.dex"; echo 'echo fetched' > "$1/action.sh"
  # shellcheck disable=SC2016
  printf '[ -d "$MODPATH/zygisk" ] && [ -d "$OMK_TEST_ADB/modules/playintegrityfix" ] && touch "$OMK_TEST_ADB/modules/playintegrityfix/remove"\ntrue\n' > "$1/customize.sh"
  # shellcheck disable=SC2016
  printf 'MODPATH="${0%%/*}"\n. "$MODPATH/customize.sh"\n' > "$1/post-fs-data.sh"
}
zipof() { rm -f "$T/$2"; (cd "$1" && zip -q -r "$T/$2" .); }
new() {  # manager: ksu | magisk
  T=$(mktemp -d); export OMK_TEST_ADB="$T/adb" OMK_TEST_TMP="$T/tmp" OMK_TEST_BOOTID_FILE="$T/bootid" OMK_TEST_MGR="$1" KILL_LOG="$T/kill.log"
  A="$T/adb"; L="$A/modules/playintegrityfix"; F="$A/modules/playintegrityfork"; FS="$A/modules_update/playintegrityfork"
  SO="$A/pif_script_only"; PK="$A/omk_control/pif_pick"; P="$A/omk_control/update.progress"; BOOTN=1
  mkdir -p "$A/modules" "$A/modules_update" "$A/omk_control" "$T/tmp" "$T/bin"; echo boot-1 > "$T/bootid"; : > "$KILL_LOG"
  # shellcheck disable=SC2016
  printf '#!/bin/sh\nA=$OMK_TEST_ADB; id=$(unzip -p "$1" module.prop | sed -n "s/^id=//p")\nMODPATH=$A/modules_update/$id; rm -rf "$MODPATH"; mkdir -p "$MODPATH" "$A/modules/$id"\nunzip -o -q "$1" -d "$MODPATH"\n[ -f "$MODPATH/customize.sh" ] && . "$MODPATH/customize.sh"\ntouch "$A/modules/$id/update"; rm -f "$A/modules/$id/remove" "$A/modules/$id/disable"; cp "$MODPATH/module.prop" "$A/modules/$id/module.prop"\necho "installed $id"\n' > "$T/bin/mgr"
  # shellcheck disable=SC2016
  printf '#!/bin/sh\necho "$*" >> "$KILL_LOG"\n' > "$T/bin/killall"; chmod +x "$T/bin/mgr" "$T/bin/killall"
  export OMK_TEST_MANAGER="$T/bin/mgr"
}
prune() { for d in "$A"/modules/*/; do [ -f "$d/remove" ] && rm -rf "$d"; done; return 0; }
boot() {
  for s in "$A"/modules_update/*/; do
    [ -d "$s" ] || continue
    id=$(basename "$s"); l="$A/modules/$id"; dis=0; rem=0; [ -f "$l/disable" ] && dis=1; [ -f "$l/remove" ] && rem=1
    rm -rf "$l"; mv "$s" "$l"; [ "$rem" = 1 ] && : > "$l/remove"; [ "$rem" = 0 ] && [ "$dis" = 1 ] && : > "$l/disable"
  done
  prune; for d in "$A"/modules/*/; do rm -f "$d/update"; done
  BOOTN=$((BOOTN + 1)); echo "boot-$BOOTN" > "$T/bootid"
  for d in "$A"/modules/*/; do [ -f "$d/disable" ] || [ ! -f "$d/post-fs-data.sh" ] || sh "$d/post-fs-data.sh"; done
  [ "$OMK_TEST_MGR" = magisk ] && prune
  # the addon's service.sh, its two lines about the providers
  PATH="$T/bin:$PATH" sh module/pif_pick.sh sync boot; sh module/pif_check.sh snapshot
}
# PIF Inject installed and running since the last boot
start_inject() { new "$1"; inject "$L" v4.8 480 NATIVE_I; boot; fork "$T/fk" v19-Canary 26121301 NATIVE_F; zipof "$T/fk" fork.zip; }

# ---- KernelSU: Play Integrity Fork added next to PIF Inject
start_inject ksu
chk "the service line asks for the boot sync" 'grep -q "pif_pick.sh\" sync boot" module/service.sh'
O=$(R pif-install "$T/fork.zip" "" off)
chk "add: installed paused, nothing to reboot for" '[ "$(val "$O")" = ok ] && has "$O" UPD_WHY=off && has "$O" UPD_APPLY=hot && [ -f "$FS/classes.dex.omkpause" ] && [ ! -f "$FS/classes.dex" ] && [ ! -f "$FS/disable" ]'
chk "add: the removal its installer asked for PIF Inject is taken back" '[ ! -f "$L/remove" ] && grep -q "marked playintegrityfix for removal: taken back" "$P"'
chk "add: PIF Inject is the pick and keeps running" '[ "$(cat "$PK")" = playintegrityfix ] && [ ! -f "$SO" ] && modline playintegrityfix | grep -q "|inject|1|active||480|1|"'
chk "add: the staged fork counts as paused, not as a second one running" 'modline playintegrityfork | grep -q "|fork|1|paused|installed|26121301|1|0|0|0|1$" && st | grep -qx "PIF_CONFLICT="'
chk "status: this manager keeps both" 'st | grep -qx "PIF_MGR=ksu" && st | grep -qx "PIF_KEEP2=1"'
boot
chk "boot 1: both are still there, the fork's marker on PIF Inject is taken off" '[ -d "$L" ] && [ -d "$F" ] && [ ! -f "$L/remove" ]'
chk "boot 1: PIF Inject runs, the fork is loaded and paused, nothing waits for a reboot" 'modline playintegrityfix | grep -q "|1|active||480|1|0|1|1|0$" && modline playintegrityfork | grep -q "|1|paused||26121301|1|0|1|1|1$" && ! st | grep -q "|restart|"'
boot
chk "boot 2: PIF Inject is not removed" '[ -d "$L" ] && [ -d "$F" ] && [ ! -f "$L/remove" ]'
: > "$KILL_LOG"; O=$(R pif-use playintegrityfork playintegrityfix playintegrityfork)
chk "switch: live, the fork takes over, PIF Inject paused by its own switch" 'has "$O" PICK_HOT=1 && has "$O" PICK_LIVE=1 && [ -f "$F/classes.dex" ] && [ -f "$SO" ] && grep -q com.google.android.gms.unstable "$KILL_LOG"'
boot
chk "boot 3: the pick holds, PIF Inject still there and paused" '[ -d "$L" ] && [ ! -f "$L/remove" ] && modline playintegrityfork | grep -q "|1|active|" && modline playintegrityfix | grep -q "|1|paused|"'
: > "$KILL_LOG"; R pif-use playintegrityfork playintegrityfix playintegrityfork >/dev/null
chk "picking what runs already restarts nothing" '[ ! -s "$KILL_LOG" ]'

# ---- KernelSU: switching to a provider that is not loaded yet waits for the reboot
start_inject ksu
R pif-install "$T/fork.zip" "" off >/dev/null; : > "$KILL_LOG"
O=$(R pif-use playintegrityfork playintegrityfix playintegrityfork)
chk "not loaded yet: nothing changes now" 'has "$O" PICK_LIVE=0 && [ ! -f "$SO" ] && [ -f "$FS/classes.dex.omkpause" ] && [ ! -s "$KILL_LOG" ]'
chk "not loaded yet: the pick is remembered, PIF Inject keeps running, no conflict" '[ "$(cat "$PK")" = playintegrityfork ] && modline playintegrityfix | grep -q "|1|active|" && st | grep -qx "PIF_CONFLICT=" && st | grep -qx "PIF_PICK=playintegrityfork"'
PATH="$T/bin:$PATH" sh module/pif_pick.sh sync kick
chk "not loaded yet: a sync after an update does not switch early" '[ ! -f "$SO" ] && [ -f "$FS/classes.dex.omkpause" ]'
O=$(R pif-use playintegrityfix playintegrityfix playintegrityfork)
chk "taking it back: as before, nothing to reboot for" 'has "$O" PICK_LIVE=1 && [ "$(cat "$PK")" = playintegrityfix ] && [ ! -f "$SO" ] && [ -f "$FS/classes.dex.omkpause" ]'
R pif-use playintegrityfork playintegrityfix playintegrityfork >/dev/null; boot
chk "after the reboot the picked one runs and the other is paused" '[ -f "$F/classes.dex" ] && [ -f "$SO" ] && [ -d "$L" ] && modline playintegrityfork | grep -q "|1|active|" && modline playintegrityfix | grep -q "|1|paused|"'

# ---- a removal that is waiting: only the picked one, or "keep", takes it back
: > "$L/remove"; R pif-use playintegrityfork playintegrityfix playintegrityfork >/dev/null
chk "picking the other one leaves a waiting removal alone" '[ -f "$L/remove" ]'
chk "status says it is to be removed" 'modline playintegrityfix | grep -q "|0|restart|removed|"'
O=$(R pif-keep playintegrityfix)
chk "keep takes the removal back" '[ "$(val "$O")" = ok ] && [ ! -f "$L/remove" ]'
: > "$L/remove"; R pif-use playintegrityfix playintegrityfix playintegrityfork >/dev/null
chk "picking the one to be removed keeps it" '[ ! -f "$L/remove" ]'
chk "keep: odd ids ignored" '[ -z "$(val "$(R pif-keep "../x")")" ]'

# ---- updates while two are kept
fork "$T/fk3" v19-Canary3 26121501 NATIVE_G; zipof "$T/fk3" fork3.zip       # changed native code
R pif-use playintegrityfix playintegrityfix playintegrityfork >/dev/null
O=$(R pif-install "$T/fork3.zip" playintegrityfork)
chk "paused and loaded, native code changed: waits for the reboot, the loaded files stay" 'has "$O" UPD_APPLY=reboot && has "$O" UPD_WHY=zygisk && grep -q "dex v19-Canary$" "$F/classes.dex.omkpause" && [ -d "$FS" ] && [ -f "$FS/classes.dex.omkpause" ] && [ ! -f "$FS/classes.dex" ]'
chk "...and the update of the fork did not mark PIF Inject" '[ ! -f "$L/remove" ]'
chk "...it stays paused and says a new version is waiting" 'modline playintegrityfork | grep -q "|v19-Canary3|fork|1|paused|updated|"'
boot
fork "$T/fk4" v19-Canary4 26121601 NATIVE_G; zipof "$T/fk4" fork4.zip       # the native code that is loaded now
O=$(R pif-install "$T/fork4.zip" playintegrityfork)
chk "paused and loaded, same native code: in place now, still paused" 'has "$O" UPD_APPLY=hot && grep -q "dex v19-Canary4" "$F/classes.dex.omkpause" && [ ! -f "$F/classes.dex" ] && [ ! -d "$FS" ] && [ ! -f "$L/remove" ]'
# switched off since before the boot (not loaded): in place, stays off
start_inject ksu; R pif-install "$T/fork.zip" "" off >/dev/null; rm -f "$PK"; mv "$FS/classes.dex.omkpause" "$FS/classes.dex"; : > "$FS/disable"; : > "$F/disable"; boot
fork "$T/fk3" v19-Canary3 26121501 NATIVE_G; zipof "$T/fk3" fork3.zip
O=$(R pif-install "$T/fork3.zip" playintegrityfork)
chk "switched off at boot: updated in place, still off" 'has "$O" UPD_WHY=off && has "$O" UPD_APPLY=hot && grep -q Canary3 "$F/module.prop" && [ -f "$F/disable" ] && [ ! -d "$FS" ] && [ ! -f "$L/remove" ]'
# switched off after the boot: it is still loaded, so it is no in-place case; and the update must not switch it on
start_inject ksu; : > "$L/disable"
inject "$T/in2" v4.9 490 NATIVE_J; zipof "$T/in2" inject2.zip
O=$(R pif-install "$T/inject2.zip" playintegrityfix)
chk "switched off after the boot: waits for the reboot, and stays switched off" 'has "$O" UPD_APPLY=reboot && has "$O" UPD_WHY=zygisk && [ -f "$L/disable" ] && [ -f "$A/modules_update/playintegrityfix/disable" ] && grep -q "dex v4.8" "$L/classes.dex"'

# ---- one provider alone is switched on the plain way (nothing to pause, nothing picked)
new ksu; inject "$L" v4.8 480 N; : > "$L/disable"; boot
O=$(R pif-use playintegrityfix playintegrityfix)
chk "one provider: switched on by the marker, not paused, no pick" 'has "$O" PICK_HOT=0 && [ ! -f "$L/disable" ] && [ ! -f "$SO" ] && [ ! -f "$PK" ] && modline playintegrityfix | grep -q "|1|restart|enabled|"'

# ---- Magisk: the two cannot be kept together, so the plain way
start_inject magisk
chk "magisk: status says so" 'st | grep -qx "PIF_MGR=magisk" && st | grep -qx "PIF_KEEP2=0"'
O=$(R pif-install "$T/fork.zip" "" switch)
chk "magisk switch: the new one takes over at the next reboot" 'has "$O" UPD_APPLY=reboot && has "$O" UPD_WHY=switch && [ ! -f "$FS/disable" ] && [ -f "$FS/classes.dex" ] && [ -f "$L/disable" ] && [ ! -f "$PK" ]'
boot
chk "magisk switch: after the reboot the fork runs alone" '[ -d "$F" ] && [ ! -d "$L" ] && modline playintegrityfork | grep -q "|1|active|"'
inject "$T/in2" v4.9 490 NATIVE_J; zipof "$T/in2" inject2.zip
O=$(R pif-install "$T/inject2.zip" "" switch)
boot
chk "magisk switch back: PIF Inject runs, the fork stays installed and off" 'has "$O" UPD_WHY=switch && [ -d "$L" ] && [ ! -f "$L/remove" ] && [ -f "$F/disable" ] && modline playintegrityfix | grep -q "|1|active|"'
O=$(R pif-use playintegrityfork playintegrityfix playintegrityfork)
chk "magisk: picking is the plain way (markers, a reboot)" 'has "$O" PICK_HOT=0 && [ ! -f "$F/disable" ] && [ -f "$L/disable" ] && [ ! -f "$PK" ] && [ ! -f "$SO" ]'
start_inject magisk
O=$(R pif-install "$T/fork.zip" "" off)
chk "magisk add beside: switched off, PIF Inject not marked" 'has "$O" UPD_WHY=off && [ -f "$FS/disable" ] && [ ! -f "$L/remove" ] && [ ! -f "$PK" ]'
boot
chk "magisk add beside: PIF Inject still runs after the reboot" '[ -d "$L" ] && modline playintegrityfix | grep -q "|1|active|" && [ -f "$F/disable" ]'

# ---- what pif_check.sh reports
new ksu; inject "$L" v4.8 480 N; mv "$L/action.sh" "$L/action.sh.old"
chk "PIF Inject's action set aside by its own boot script still counts" 'modline playintegrityfix | grep -q "|480|1|0|1|1|0$"'
new ksu; fork "$F" v19 1 N; mv "$F/action.sh" "$F/action.sh.old"
chk "...but only for PIF Inject" 'modline playintegrityfork | grep -q "|1|1|0|0|1|0$"'
new ksu; inject "$L" v4.8 480 N; sh module/pif_check.sh snapshot; fork "$F" v19 1 N
chk "loaded: on at boot yes, installed since no" 'modline playintegrityfix | grep -q "|1|0$" && modline playintegrityfork | grep -q "|0|0$"'
new unknown
chk "unknown manager: the two are not kept together" 'st | grep -qx "PIF_KEEP2=0"'

# ---- Play Integrity Fork from its old module id to the new one: the old copy goes, and that is not taken back
new ksu; fork "$L" v19 19000 NATIVE_O; rm -f "$L/customize.sh" "$L/post-fs-data.sh"
printf 'id=playintegrityfix\nname=Play Integrity Fork\nversion=v19\nversionCode=19000\nauthor=osm0sis & chiteroman @ xda-developers\nupdateJson=https://raw.githubusercontent.com/osm0sis/PlayIntegrityFork/main/update.json\n' > "$L/module.prop"
boot; fork "$T/fk" v19-Canary 26121301 NATIVE_F; zipof "$T/fk" fork.zip
O=$(R pif-install "$T/fork.zip" playintegrityfix)
chk "id change: the old copy is marked to go, and nothing says it stays" 'has "$O" UPD_APPLY=reboot && has "$O" UPD_WHY=id && [ -f "$L/remove" ] && grep -q "playintegrityfix is removed at the next reboot" "$P" && ! grep -q "taken back" "$P"'
boot
chk "id change: after the reboot only the new one is there, and it runs" '[ ! -d "$L" ] && [ -d "$F" ] && modline playintegrityfork | grep -q "|1|active|"'

# ---- a snapshot taken after the boot (this module installed without a reboot, a provider installed before that)
start_inject ksu; "$T/bin/mgr" "$T/fork.zip" >/dev/null; rm -f "$L/remove" "$A/omk_control/boot_modules.txt"
sh module/pif_check.sh snapshot ifnew
chk "late snapshot: a provider installed since the boot is not remembered as on" 'grep -q "^playintegrityfork|26121301|0$" "$A/omk_control/boot_modules.txt" && grep -q "^playintegrityfix|480|1$" "$A/omk_control/boot_modules.txt"'
chk "late snapshot: it is not loaded, and it was installed, not updated" 'modline playintegrityfork | grep -q "|fork|1|restart|installed|26121301|1|0|0|0|0$"'
: > "$KILL_LOG"; O=$(R pif-use playintegrityfork playintegrityfix playintegrityfork)
chk "late snapshot: switching to it waits for the reboot, PIF Inject keeps running" 'has "$O" PICK_LIVE=0 && [ ! -f "$SO" ] && [ ! -s "$KILL_LOG" ] && modline playintegrityfix | grep -q "|1|active|"'

# ---- nothing stays paused without a pick
start_inject ksu; R pif-install "$T/fork.zip" "" off >/dev/null; boot
R pif-use playintegrityfork playintegrityfix playintegrityfork >/dev/null
chk "leftover: paused as picked" '[ -f "$SO" ] && [ -f "$A/omk_control/pif_so_ours" ] && [ -f "$PK" ]'
rm -f "$PK"; mv "$F/classes.dex" "$F/classes.dex.omkpause"; : > "$KILL_LOG"
PATH="$T/bin:$PATH" sh module/pif_pick.sh sync
chk "leftover: a sync without a pick frees both" '[ ! -f "$SO" ] && [ ! -f "$A/omk_control/pif_so_ours" ] && [ -f "$F/classes.dex" ] && [ ! -f "$F/classes.dex.omkpause" ] && [ ! -s "$KILL_LOG" ]'
: > "$SO"; PATH="$T/bin:$PATH" sh module/pif_pick.sh sync boot
chk "leftover: a script-only mode set in PIF Inject's own WebUI is not ours to clear" '[ -f "$SO" ] && [ ! -s "$KILL_LOG" ]'

rm -rf "$T"
exit $fail
