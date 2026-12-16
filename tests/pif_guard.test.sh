#!/bin/sh
# Fixture test for module/pif_guard.sh: a Play Integrity provider updated in the root manager (the Update button on
# its card) must not remove the other provider, switch on one that was off, or undo the hot-swap pause, whether the
# phone reboots right away or later. The stand-in manager and boot follow the real ones (KernelSU's ksud and
# installer.sh, Magisk's util_functions.sh and boot stages), as in tests/pif_pair.test.sh:
#   installer  a new modules_update/<id>, the zip in it, its customize.sh, then the live folder's update marker
#              touched, its remove and disable markers taken off and the new module.prop copied there
#   boot       the common post-fs-data.d scripts first, then the staged copies in place (a live disable or remove
#              marker carried over), marked modules deleted, the modules' post-fs-data scripts (Magisk: marked modules
#              deleted once more), then this addon's boot lines about the providers (service.sh)
#   Play Integrity Fork (id playintegrityfork): its installer and its post-fs-data.sh mark playintegrityfix, which
#              is PIF Inject's id, for removal (its common_setup.sh)
cd "$(dirname "$0")/.." || exit 1
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
G() { PATH="$T/bin:$PATH" sh "$AD/pif_guard.sh" "$@"; }
R() { PATH="$T/bin:$PATH" sh "$AD/selfupdate.sh" "$@"; }
st() { sh "$AD/pif_check.sh"; }
modline() { st | grep "^PIF_MOD=$1|"; }
val() { printf '%s\n' "$1" | sed -n "s/^$2=//p"; }
export OMK_TEST_SETTLE=0
ALL=""

inject() {  # dir version versionCode
  mkdir -p "$1/zygisk"; printf 'id=playintegrityfix\nname=Play Integrity Fix [INJECT]\nversion=%s\nversionCode=%s\nauthor=chiteroman, KOWX712\nupdateJson=https://fastly.jsdelivr.net/gh/KOWX712/playintegrityfix@inject_s/update.json\n' "$2" "$3" > "$1/module.prop"
  echo "native $2" > "$1/zygisk/arm64-v8a.so"; echo "dex $2" > "$1/classes.dex"
}
fork() {  # dir version versionCode
  mkdir -p "$1/zygisk"; printf 'id=playintegrityfork\nname=Play Integrity Fork\nversion=%s\nversionCode=%s\nauthor=osm0sis & chiteroman @ xda-developers\nupdateJson=https://github.com/Najip-dev/PlayIntegrityFork/releases/download/Canary/update.json\n' "$2" "$3" > "$1/module.prop"
  echo "native $2" > "$1/zygisk/arm64-v8a.so"; echo "dex $2" > "$1/classes.dex"
  # shellcheck disable=SC2016
  printf '[ -d "$MODPATH/zygisk" ] && [ -d "$OMK_TEST_ADB/modules/playintegrityfix" ] && touch "$OMK_TEST_ADB/modules/playintegrityfix/remove"\ntrue\n' > "$1/customize.sh"
  # shellcheck disable=SC2016
  printf 'MODPATH="${0%%/*}"\n. "$MODPATH/customize.sh"\n' > "$1/post-fs-data.sh"
}
zipof() { rm -f "$T/$2"; (cd "$1" && zip -q -r "$T/$2" .); }
new() {  # manager: ksu | magisk
  T=$(mktemp -d); ALL="$ALL $T"; export OMK_TEST_ADB="$T/adb" OMK_TEST_TMP="$T/tmp" OMK_TEST_BOOTID_FILE="$T/bootid" OMK_TEST_MGR="$1" KILL_LOG="$T/kill.log" MGR_CLOCK="$T/clock"
  A="$T/adb"; L="$A/modules/playintegrityfix"; F="$A/modules/playintegrityfork"
  LS="$A/modules_update/playintegrityfix"; FS="$A/modules_update/playintegrityfork"
  AD="$A/modules/omk_control"; H="$A/post-fs-data.d/omk_control_pif_guard.sh"
  SO="$A/pif_script_only"; PK="$A/omk_control/pif_pick"; GL="$A/omk_control/pif_guard.log"; B="$A/omk_control/pif_guard.base"; BOOTN=1
  mkdir -p "$A/modules" "$A/modules_update" "$A/omk_control" "$T/tmp" "$T/bin" "$AD"; echo boot-1 > "$T/bootid"; : > "$KILL_LOG"
  cp module/*.sh "$AD/"; printf 'id=omk_control\nname=OhMyKeymint-webui-addon\nversion=v1\nversionCode=1\n' > "$AD/module.prop"
  # The manager's installer. Its update marker gets a time of its own clock (one step per install, in the past), so
  # installs right after each other differ as they do on a phone. MGR_HALF=1 stops it where a provider's customize.sh
  # has run and the marker is not touched yet (an install still going on); "finish" does the rest.
  # shellcheck disable=SC2016
  printf '#!/bin/sh\nA=$OMK_TEST_ADB; id=$(unzip -p "$1" module.prop | sed -n "s/^id=//p")\nMODPATH=$A/modules_update/$id; rm -rf "$MODPATH"; mkdir -p "$MODPATH" "$A/modules/$id"\nunzip -o -q "$1" -d "$MODPATH"\n[ -f "$MODPATH/customize.sh" ] && . "$MODPATH/customize.sh"\n[ -n "$MGR_HALF" ] && exit 0\nexec "${0%%/*}/finish" "$id"\n' > "$T/bin/mgr"
  # shellcheck disable=SC2016
  printf '#!/bin/sh\nA=$OMK_TEST_ADB; id=$1; MODPATH=$A/modules_update/$id\nn=$(cat "$MGR_CLOCK" 2>/dev/null || echo 1000000000); n=$((n + 7)); echo $n > "$MGR_CLOCK"\ntouch "$A/modules/$id/update"; touch -d "@$n" "$A/modules/$id/update"; rm -f "$A/modules/$id/remove" "$A/modules/$id/disable"; cp "$MODPATH/module.prop" "$A/modules/$id/module.prop"\necho "installed $id"\n' > "$T/bin/finish"
  # shellcheck disable=SC2016
  printf '#!/bin/sh\necho "$*" >> "$KILL_LOG"\n' > "$T/bin/killall"; chmod +x "$T/bin/mgr" "$T/bin/finish" "$T/bin/killall"
  export OMK_TEST_MANAGER="$T/bin/mgr"
}
mup() { "$T/bin/mgr" "$T/$1" >/dev/null; }    # the Update button on the provider's card in the manager
prune() { for d in "$A"/modules/*/; do [ -f "$d/remove" ] && rm -rf "$d"; done; return 0; }
boot() {
  for s in "$A"/post-fs-data.d/*; do [ -x "$s" ] && sh "$s"; done
  for s in "$A"/modules_update/*/; do
    [ -d "$s" ] || continue
    id=$(basename "$s"); l="$A/modules/$id"; dis=0; rem=0; [ -f "$l/disable" ] && dis=1; [ -f "$l/remove" ] && rem=1
    rm -rf "$l"; mv "$s" "$l"; [ "$rem" = 1 ] && : > "$l/remove"; [ "$rem" = 0 ] && [ "$dis" = 1 ] && : > "$l/disable"
  done
  prune; for d in "$A"/modules/*/; do rm -f "$d/update"; done
  BOOTN=$((BOOTN + 1)); echo "boot-$BOOTN" > "$T/bootid"
  for d in "$A"/modules/*/; do [ -f "$d/disable" ] || [ ! -f "$d/post-fs-data.sh" ] || sh "$d/post-fs-data.sh"; done
  [ "$OMK_TEST_MGR" = magisk ] && prune
  # this addon's service.sh, its lines about the providers (not run while it is switched off)
  [ -f "$AD/disable" ] && return 0
  PATH="$T/bin:$PATH" sh "$AD/pif_pick.sh" sync boot; sh "$AD/pif_check.sh" snapshot
  sh "$AD/pif_guard.sh" install; sh "$AD/pif_guard.sh" base
}
# KernelSU: PIF Inject runs, Play Integrity Fork added from the Play Integrity tab (paused beside it), one boot since
pair() {
  new ksu; inject "$L" v4.8 480; boot
  fork "$T/fk" v19-Canary 19001; zipof "$T/fk" fork.zip
  R pif-install "$T/fork.zip" "" off >/dev/null; boot
  fork "$T/fk2" v20-Canary 20001; zipof "$T/fk2" fork2.zip
}

# ---- the boot lines and the other places that keep the guard in place
chk "service.sh puts the boot part in place and records the state, after the boot sync" 'grep -q "pif_guard.sh\" install; sh \"\$MODDIR/pif_guard.sh\" base" module/service.sh && [ "$(grep -n "pif_pick.sh\" sync boot" module/service.sh | cut -d: -f1)" -lt "$(grep -n "pif_guard.sh\" install" module/service.sh | cut -d: -f1)" ]'
chk "the installer, the hot-install run script and the uninstaller know it" 'grep -q "pif_guard.sh\" install" module/customize.sh && grep -q "pif_guard.sh\" install" module/omk_hot.sh && grep -q "post-fs-data.d/omk_control_pif_guard.sh" module/uninstall.sh'

# ---- KernelSU, two providers kept: Play Integrity Fork updated in the manager, the monitor looks before the reboot
pair
chk "pair: PIF Inject runs, the fork is loaded and paused" 'modline playintegrityfix | grep -q "|1|active|" && modline playintegrityfork | grep -q "|1|paused|" && [ "$(cat "$PK")" = playintegrityfix ]'
chk "pair: the boot part is in place, executable" '[ -x "$H" ] && grep -q "pif_guard.sh\" boot" "$H"'
mup fork2.zip
chk "manager update: its installer marked PIF Inject for removal and brought the fork's classes.dex back (as upstream does)" '[ -f "$L/remove" ] && [ -f "$FS/classes.dex" ]'
O=$(G look)
chk "look: the removal is taken back" '[ "$(val "$O" GUARD_RESULT)" = fixed ] && [ "$(val "$O" GUARD_UPDATED)" = playintegrityfork ] && [ "$(val "$O" GUARD_KEPT)" = playintegrityfix ] && [ ! -f "$L/remove" ]'
chk "look: the staged fork is paused like the live one, PIF Inject keeps running" '[ -f "$FS/classes.dex.omkpause" ] && [ ! -f "$FS/classes.dex" ] && [ ! -f "$SO" ] && [ "$(val "$O" GUARD_PICK)" = 1 ]'
chk "look: it is in the guard's log" 'grep -q "playintegrityfork was updated in the module manager (to v20-Canary" "$GL" && grep -q "playintegrityfix: the installer of playintegrityfork marked it for removal: taken back" "$GL"'
chk "look again: nothing new" '[ "$(val "$(G look)" GUARD_RESULT)" = none ]'
boot
chk "boot: both still installed, PIF Inject runs, the fork v20 is loaded and paused" '[ -d "$L" ] && [ ! -f "$L/remove" ] && modline playintegrityfix | grep -q "|1|active|" && modline playintegrityfork | grep -q "|v20-Canary|fork|1|paused|"'
boot
chk "boot 2: still both (the fork's own boot marker is taken off by the boot sync, as before)" '[ -d "$L" ] && [ -d "$F" ] && [ ! -f "$L/remove" ]'

# ---- the same, but the phone is rebooted right after the update: the boot part acts before the manager does
pair; mup fork2.zip
sh "$H"
chk "boot part: the removal is taken back before the manager deletes marked modules" '[ ! -f "$L/remove" ] && grep -q "taken back" "$GL"'
chk "boot part: the staged fork is paused before it is put in place" '[ -f "$FS/classes.dex.omkpause" ] && [ ! -f "$FS/classes.dex" ]'
boot
chk "reboot right away: PIF Inject still there and running, the fork v20 paused" '[ -d "$L" ] && modline playintegrityfix | grep -q "|1|active|" && modline playintegrityfork | grep -q "|v20-Canary|fork|1|paused|"'
pair; mup fork2.zip; boot
chk "reboot right away (one boot, the boot part run by it): PIF Inject still there" '[ -d "$L" ] && modline playintegrityfix | grep -q "|1|active|"'

# ---- the fork picked, PIF Inject paused: the fork's update must not remove the paused one
pair; R pif-use playintegrityfork playintegrityfix playintegrityfork >/dev/null; boot
mup fork2.zip; boot
chk "fork picked: PIF Inject stays, paused, the fork v20 runs" '[ -d "$L" ] && [ -f "$SO" ] && modline playintegrityfix | grep -q "|1|paused|" && modline playintegrityfork | grep -q "|v20-Canary|fork|1|active|"'

# ---- a removal the user asked for is the user's
pair; : > "$L/remove"; G look >/dev/null; mup fork2.zip
O=$(G look)
chk "removal asked for before the update: it stays" '[ -z "$(val "$O" GUARD_KEPT)" ] && [ -f "$L/remove" ]'
boot
chk "...and PIF Inject is removed at the reboot" '[ ! -d "$L" ] && [ -d "$F" ]'
pair; mup fork2.zip; G look >/dev/null; : > "$L/remove"
chk "removal asked for after the update was repaired: it stays" '[ "$(val "$(G look)" GUARD_RESULT)" = none ] && [ -f "$L/remove" ]'
sh "$H"
chk "...the boot part leaves it too" '[ -f "$L/remove" ]'

# ---- a provider that was switched off stays off (any manager, any pair)
new ksu; inject "$L" v4.8 480; : > "$L/disable"; boot
inject "$T/in2" v4.9 490; zipof "$T/in2" inject2.zip; mup inject2.zip
chk "manager update of a switched-off provider: its installer switched it on (as the managers do)" '[ ! -f "$L/disable" ]'
O=$(G look)
chk "look: switched off again, live and staged" '[ "$(val "$O" GUARD_OFF)" = playintegrityfix ] && [ -f "$L/disable" ] && [ -f "$LS/disable" ] && grep -q "it was switched off before the update" "$GL"'
boot
chk "boot: updated and still off" 'modline playintegrityfix | grep -q "|v4.9|inject|0|inactive|disabled|"'
new ksu; inject "$L" v4.8 480; : > "$L/disable"; boot; inject "$T/in2" v4.9 490; zipof "$T/in2" inject2.zip; mup inject2.zip; boot
chk "reboot right away: updated and still off" 'modline playintegrityfix | grep -q "|v4.9|inject|0|inactive|disabled|"'

# ---- Magisk, the plain way: PIF Inject runs, the fork beside it switched off; the fork updated, reboot right away
new magisk; inject "$L" v4.8 480; boot; fork "$T/fk" v19-Canary 19001; zipof "$T/fk" fork.zip
R pif-install "$T/fork.zip" "" off >/dev/null; boot
fork "$T/fk2" v20-Canary 20001; zipof "$T/fk2" fork2.zip; mup fork2.zip
chk "magisk: the installer marked PIF Inject and switched the fork on" '[ -f "$L/remove" ] && [ ! -f "$F/disable" ]'
boot
chk "magisk: PIF Inject still runs, the fork v20 stays off" '[ -d "$L" ] && modline playintegrityfix | grep -q "|1|active|" && modline playintegrityfork | grep -q "|v20-Canary|fork|0|inactive|"'

# ---- a first install from the manager is left to its installer (it may be meant to replace the other one)
new ksu; inject "$L" v4.8 480; boot; fork "$T/fk" v19-Canary 19001; zipof "$T/fk" fork.zip; mup fork.zip
chk "first install from the manager: nothing done" '[ "$(val "$(G look)" GUARD_RESULT)" = none ] && [ -f "$L/remove" ]'
boot
chk "...the fork takes PIF Inject's place, as its installer said" '[ ! -d "$L" ] && modline playintegrityfork | grep -q "|1|active|"'

# ---- the Fork's own move from id playintegrityfix to playintegrityfork: that old copy is meant to go
new ksu; fork "$L" v19 19000; rm -f "$L/customize.sh" "$L/post-fs-data.sh"
printf 'id=playintegrityfix\nname=Play Integrity Fork\nversion=v19\nversionCode=19000\nauthor=osm0sis & chiteroman @ xda-developers\nupdateJson=https://raw.githubusercontent.com/osm0sis/PlayIntegrityFork/main/update.json\n' > "$L/module.prop"
fork "$F" v19-Canary 19001; boot; rm -f "$L/remove"; G base
fork "$T/fk2" v20-Canary 20001; zipof "$T/fk2" fork2.zip; mup fork2.zip
chk "same provider under its former id: its removal stays" '[ -z "$(val "$(G look)" GUARD_KEPT)" ] && [ -f "$L/remove" ]'

# ---- this addon's own provider steps: the guard waits, and nothing is left to repair afterwards
pair; sh -c 'sleep 20 & wait' selfupdate >/dev/null 2>&1 & HP=$!; sleep 1; echo "$HP" > "$A/omk_control/pif_guard.hold"
mup fork2.zip
chk "held while this addon installs: nothing changed" '[ "$(val "$(G look)" GUARD_RESULT)" = held ] && [ -f "$L/remove" ]'
kill "$HP" 2>/dev/null; wait "$HP" 2>/dev/null
chk "a hold whose process is gone counts for nothing" '[ "$(val "$(G look)" GUARD_RESULT)" = fixed ] && [ ! -f "$L/remove" ]'
pair; fork "$T/fk3" v20 20000; zipof "$T/fk3" fork3.zip
O=$(R pif-install "$T/fork3.zip" playintegrityfork)
chk "update from the Play Integrity tab: done by it, no hold left, nothing for the guard" '[ "$(val "$O" UPD_RESULT)" = ok ] && [ ! -f "$A/omk_control/pif_guard.hold" ] && [ ! -f "$L/remove" ] && [ "$(val "$(G look)" GUARD_RESULT)" = none ]'
pair; mup fork2.zip
O=$(R pif-use playintegrityfork playintegrityfix playintegrityfork)
chk "a switch in the tab right after a manager update: the update is repaired first" '[ "$(val "$O" UPD_RESULT)" = ok ] && [ ! -f "$L/remove" ] && grep -q "taken back" "$GL"'

# ---- an install still going on: nothing changed or recorded until it is done
pair; cp "$B" "$T/base.before"
MGR_HALF=1 "$T/bin/mgr" "$T/fork2.zip" >/dev/null
O=$(G look)
chk "busy: the removal its customize.sh made is not taken for the user's" '[ "$(val "$O" GUARD_RESULT)" = busy ] && [ -f "$L/remove" ] && cmp -s "$B" "$T/base.before"'
"$T/bin/finish" playintegrityfork >/dev/null
O=$(G look)
chk "busy: once it is done, it is repaired" '[ "$(val "$O" GUARD_RESULT)" = fixed ] && [ ! -f "$L/remove" ]'
pair; mkdir -p "$FS"; echo x > "$FS/leftover"; touch -d "@$(( $(date +%s) - 600 ))" "$FS"
chk "an old staged folder without a new update marker is not an install" '[ "$(val "$(G look)" GUARD_RESULT)" = none ]'

# ---- switched off in the manager: nothing at all
pair; : > "$AD/disable"; mup fork2.zip; boot
chk "addon switched off: the boot part does nothing (PIF Inject removed, as without the guard)" '[ ! -d "$L" ]'

# ---- the boot part itself
new ksu; G install
chk "install: an executable common post-fs-data script" '[ -x "$H" ] && head -n 1 "$H" | grep -q "^#!/system/bin/sh"'
cp "$H" "$T/hook.before"; G install
chk "install again: the same file" 'cmp -s "$H" "$T/hook.before"'
echo old > "$H"; G install
chk "install: an older copy is replaced" 'cmp -s "$H" "$T/hook.before"'
sh "$AD/uninstall.sh" >/dev/null 2>&1
chk "uninstall: it is gone" '[ ! -e "$H" ]'
new ksu; G install; rm -rf "$AD" "$A/omk_control"; sh "$H"
chk "this addon gone: it deletes itself at the next boot" '[ ! -e "$H" ]'
new ksu; G install; rm -rf "$AD"; sh "$H"
chk "only the module folder missing (mounted later on old managers): it stays" '[ -e "$H" ]'

# ---- the guard came after the update (no record yet: this addon installed or updated since). A removal marker counts as
# the installer's only when it was made within that install (its time next to the provider's update marker).
pair; mup fork2.zip; rm -f "$B"; touch -d "@$(stat -c %Y "$F/update")" "$L/remove"
O=$(G look)
chk "no record yet: the removal its installer made is taken back" '[ "$(val "$O" GUARD_KEPT)" = playintegrityfix ] && [ ! -f "$L/remove" ] && [ -f "$B" ]'
pair; mup fork2.zip; rm -f "$B"; touch -d "@$(( $(stat -c %Y "$F/update") - 3600 ))" "$L/remove"
chk "no record yet: a removal from long before that install stays" '[ -z "$(val "$(G look)" GUARD_KEPT)" ] && [ -f "$L/remove" ]'
pair; mup fork2.zip; rm -f "$B"; touch -d "@$(stat -c %Y "$F/update")" "$L/remove"; sh "$H"
chk "no record yet, reboot right away: the boot part takes it back too" '[ ! -f "$L/remove" ]'
new ksu; inject "$L" v4.8 480; : > "$L/disable"; boot; inject "$T/in2" v4.9 490; zipof "$T/in2" inject2.zip; mup inject2.zip; rm -f "$B"
chk "no record yet: nothing known about a switch before, so nothing is switched off" '[ -z "$(val "$(G look)" GUARD_OFF)" ] && [ ! -f "$L/disable" ]'

# ---- what the Health card reads (status) and its fix (deploy)
new ksu
chk "status: no provider -> none" '[ "$(val "$(G status)" GUARD_STATE)" = none ]'
pair
O=$(G status)
chk "status: boot script and record in place, no monitor -> mon" '[ "$(val "$O" GUARD_STATE)" = mon ] && [ "$(val "$O" GUARD_HOOK)" = ok ] && [ "$(val "$O" GUARD_BASE)" = ok ] && [ "$(val "$O" GUARD_MON)" = stopped ] && [ "$(val "$O" GUARD_PROVIDERS)" = 2 ]'
sh -c 'sleep 20 & wait' autotarget >/dev/null 2>&1 & MP=$!; sleep 1; echo "$MP" > "$A/omk_control/autotarget.pid"; echo 1 > "$A/omk_control/pif_guard.mon"
chk "status: a monitor started by a version without the guard -> mon (old)" '[ "$(val "$(G status)" GUARD_MON)" = old ]'
kill "$MP" 2>/dev/null; wait "$MP" 2>/dev/null; rm -f "$A/omk_control/autotarget.pid"
echo old > "$H"
chk "status: an old boot script -> hook" '[ "$(val "$(G status)" GUARD_STATE)" = hook ] && [ "$(val "$(G status)" GUARD_HOOK)" = old ]'
mup fork2.zip
O=$(G status)
chk "status: an update from the manager not repaired yet -> pending, with its name" '[ "$(val "$O" GUARD_STATE)" = pending ] && [ "$(val "$O" GUARD_PENDING)" = playintegrityfork ] && [ "$(val "$O" GUARD_PENDING_ARG)" = "playintegrityfork=Play Integrity Fork" ] && [ -f "$L/remove" ]'
printf 'x\n' > "$T/pkgs.list"; printf 'package:com.example.a\n' > "$T/pm.txt"
export OMK_TEST_PKGLIST="$T/pkgs.list" OMK_TEST_PM="$T/pm.txt" OMK_TEST_INTERVAL=1
O=$(G deploy)
chk "deploy: the update repaired, boot script renewed, monitor runs the guard, all in place" '[ "$(val "$O" GUARD_RESULT)" = ok ] && [ "$(val "$O" GUARD_KEPT)" = playintegrityfix ] && [ ! -f "$L/remove" ] && [ -f "$FS/classes.dex.omkpause" ] && [ -x "$H" ] && grep -q "pif_guard.sh\" boot" "$H" && [ "$(val "$O" GUARD_STATE)" = ok ]'
chk "deploy again: nothing to repair, still ok" 'O=$(G deploy); [ "$(val "$O" GUARD_RESULT)" = ok ] && [ -z "$(val "$O" GUARD_KEPT)" ] && [ "$(val "$O" GUARD_STATE)" = ok ]'
sh "$AD/autotarget.sh" stop
unset OMK_TEST_PKGLIST OMK_TEST_PM OMK_TEST_INTERVAL
pair; cp "$B" "$T/base.before"; MGR_HALF=1 "$T/bin/mgr" "$T/fork2.zip" >/dev/null
chk "status: a provider being installed right now -> busy" '[ "$(val "$(G status)" GUARD_STATE)" = busy ]'

# ---- the new-app monitor looks within one interval
pair
printf 'x\n' > "$T/pkgs.list"; printf 'package:com.example.a\n' > "$T/pm.txt"
export OMK_TEST_PKGLIST="$T/pkgs.list" OMK_TEST_PM="$T/pm.txt" OMK_TEST_INTERVAL=1
PATH="$T/bin:$PATH" sh "$AD/autotarget.sh" start
sleep 2; mup fork2.zip
n=0; until [ ! -f "$L/remove" ] || [ "$n" -ge 10 ]; do sleep 1; n=$((n + 1)); done
chk "monitor: the removal is taken back within a few looks" '[ ! -f "$L/remove" ] && [ -f "$FS/classes.dex.omkpause" ]'
chk "monitor: it marks that it runs the guard (Health card)" '[ "$(cat "$A/omk_control/pif_guard.mon")" = "$(cat "$A/omk_control/autotarget.pid")" ] && [ "$(val "$(G status)" GUARD_MON)" = ok ]'
S1=$(G sig); : > "$L/disable"
chk "signature: a marker change shows" '[ "$(G sig)" != "$S1" ]'
sh "$AD/autotarget.sh" stop
unset OMK_TEST_PKGLIST OMK_TEST_PM OMK_TEST_INTERVAL

# shellcheck disable=SC2086
rm -rf $ALL
exit $fail
