#!/system/bin/sh
# Looks for a Play Integrity provider module (PIF Inject / PIF by KOWX712, Play Integrity Fork by osm0sis,
# or a similar one) and for the Zygisk backend, and prints KEY=VALUE lines for the WebUI.
#   sh pif_check.sh             print the state
#   sh pif_check.sh snapshot    remember which of these modules are enabled right now
#   sh pif_check.sh snapshot ifnew   same, but only when nothing was remembered since this boot
# A module that was enabled, updated or installed after the boot only takes effect after a restart.
# The snapshot taken at boot is what the current state is compared with.
#
# PIF_STATUS: active | restart | inactive | missing
# PIF_REASON: installed | updated | enabled | disabled | removed | ""   (why a restart is needed, or "disabled")
# PIF_MOD lines (one per installed provider), see below for the fields
# PIF_CONFLICT: ids of the providers when more than one is enabled
# PIF_MGR: ksu | apatch | magisk | unknown   the root manager that installs the modules
# PIF_KEEP2: 1 when PIF Inject and Play Integrity Fork can stay installed together on this manager, else 0 (see mgr)
# PIF_VARIANT: inject (PIF Inject, KOWX712) | main (PIF, KOWX712, no inject) | fork (osm0sis) | other
#   The variant is a guess from the name, author and update link in module.prop; the name and version are shown as they are.

ADB="${OMK_TEST_ADB:-/data/adb}"
MODS="$ADB/modules"; UPD="$ADB/modules_update"
SNAP="$ADB/omk_control/boot_modules.txt"
BOOT=$(cat "${OMK_TEST_BOOTID_FILE:-/proc/sys/kernel/random/boot_id}" 2>/dev/null)

# This script runs every time the WebUI opens (while the page waits for it) and again in the Health check, and it looks
# at every installed module. So the per-module work uses shell built-ins only: starting a process (sed, tr, basename,
# even a $(...) subshell) for each module is what made it slow on older phones with many modules.
#   propv KEY FILE   one key of a module.prop into $PV (no process, no subshell)
#   prop KEY FILE    the same, printed
#   letters in patterns are written in both cases ([Pp][Ll]...) instead of lower-casing the text with tr
_CR=$(printf '\r'); _TAB=$(printf '\t')
propv() { PV=""; { while IFS= read -r _l || [ -n "$_l" ]; do case "$_l" in "$1="*) _l=${_l#*=}; PV=${_l%"$_CR"}; return 0 ;; esac; done < "$2"; } 2>/dev/null; return 0; }
prop() { propv "$1" "$2"; [ -n "$PV" ] && printf '%s\n' "$PV"; return 0; }

is_pif() {
  case "$1 $2" in
    *[Pp][Ll][Aa][Yy][Ii][Nn][Tt][Ee][Gg][Rr][Ii][Tt][Yy]*) return 0 ;;
    *[Pp][Ll][Aa][Yy]" "[Ii][Nn][Tt][Ee][Gg][Rr][Ii][Tt][Yy]*) return 0 ;;
    *[Pp][Ll][Aa][Yy]_[Ii][Nn][Tt][Ee][Gg][Rr][Ii][Tt][Yy]*) return 0 ;;
    *[Pp][Ll][Aa][Yy]-[Ii][Nn][Tt][Ee][Gg][Rr][Ii][Tt][Yy]*) return 0 ;;
  esac
  return 1
}
# Candidate ids: every module folder (live or pending) that looks like a Play Integrity provider.
ids() {
  for d in "$MODS"/*/ "$UPD"/*/; do
    [ -f "$d/module.prop" ] || continue
    i=${d%/}; i=${i##*/}; f="$d/module.prop"
    case "$i" in ''|.|..|-*|*[!A-Za-z0-9._-]*) continue ;; esac
    propv name "$f"
    if is_pif "$i" "$PV"; then echo "pif $i"; fi
  done | sort -u
}
live_en() { [ -f "$MODS/$1/module.prop" ] && [ ! -f "$MODS/$1/disable" ] && [ ! -f "$MODS/$1/remove" ]; }
# The module itself is in the live folder, not only what a first install leaves there until the next boot (the managers
# copy the new module.prop in and add a marker; the files wait in modules_update).
in_place() { for _f in "$MODS/$1"/*; do case "${_f##*/}" in module.prop|update|disable|remove|'*') ;; *) return 0 ;; esac; done; return 1; }
file_of() { if [ -f "$UPD/$1/module.prop" ]; then echo "$UPD/$1/module.prop"; elif [ -f "$MODS/$1/module.prop" ]; then echo "$MODS/$1/module.prop"; fi; }
# The root manager, by what installs the modules (the order selfupdate.sh uses). It matters for keeping two providers:
# Play Integrity Fork (builds with the id playintegrityfork) marks the module id playintegrityfix, which is PIF Inject's
# too, for removal every time it starts (its common_setup.sh, run by its installer and by its post-fs-data.sh).
#   KernelSU, APatch: modules marked for removal are deleted at the start of a boot, before the boot scripts run, so a
#                     marker made by a boot script waits for the next boot, and pif_pick.sh takes it off again in time.
#   Magisk:           looks at the markers once more right after the post-fs-data scripts, so PIF Inject is gone in the
#                     same boot. The two cannot stay installed together there.
mgr() {
  if [ -n "$OMK_TEST_MGR" ]; then echo "$OMK_TEST_MGR"; return; fi
  for _k in "$ADB/ksud" "$ADB/ksu/bin/ksud"; do [ -x "$_k" ] && { echo ksu; return; }; done
  for _k in "$ADB/apd" "$ADB/ap/bin/apd"; do [ -x "$_k" ] && { echo apatch; return; }; done
  command -v magisk >/dev/null 2>&1 && { echo magisk; return; }
  echo unknown
}

if [ "$1" = "snapshot" ]; then
  if [ "$2" = "ifnew" ] && [ -f "$SNAP" ] && [ "$(sed -n 's/^#boot=//p' "$SNAP" | head -n 1)" = "$BOOT" ]; then exit 0; fi
  mkdir -p "$ADB/omk_control" 2>/dev/null
  {
    echo "#boot=$BOOT"
    ids | while read -r kind i; do
      # A snapshot can be taken after the boot (ifnew: this module was installed without a reboot). A provider that
      # was installed since the boot is not running then, so it is not remembered as on.
      f=$(file_of "$i"); en=0; live_en "$i" && in_place "$i" && en=1
      echo "$i|$(prop versionCode "$f")|$en"
    done
  } > "$SNAP.$$.tmp" && mv -f "$SNAP.$$.tmp" "$SNAP" || rm -f "$SNAP.$$.tmp"
  exit 0
fi

# Is there a usable snapshot from this boot?
have_snap=0
[ -n "$BOOT" ] && [ -f "$SNAP" ] && [ "$(sed -n 's/^#boot=//p' "$SNAP" | head -n 1)" = "$BOOT" ] && have_snap=1

# the providers, looked up once (the list and the summary below both use it)
PIF_IDS=$(ids | sed -n 's/^pif //p')

# the one picked for hot swap (pif_pick.sh), when it is installed and on
PICKED=$(head -n 1 "$ADB/omk_control/pif_pick" 2>/dev/null)
pick() { # prefer the hot-swap pick, then an enabled one, then a live one, then any
  best=""; rank=9
  for i in $PIF_IDS; do
    r=3
    if [ "$i" = "$PICKED" ] && live_en "$i"; then r=-1; elif live_en "$i"; then r=0; elif [ -f "$MODS/$i/module.prop" ]; then r=1; elif [ -f "$UPD/$i/module.prop" ]; then r=2; fi
    [ "$r" -lt "$rank" ] && { best="$i"; rank="$r"; }
  done
  echo "$best"
}

# Work out everything about one module id: sets name, version, vcode, author, variant, en, status, reason.
eval_module() {
  m="$1"; f=$(file_of "$m")
  propv name "$f"; name=$PV; propv version "$f"; version=$PV; propv versionCode "$f"; vcode=$PV; propv author "$f"; author=$PV
  propv updateJson "$f"; uj=$PV
  en=0; live_en "$m" && en=1
  variant=other
  case "$name $author $uj" in
    *[Ii][Nn][Jj][Ee][Cc][Tt]*) variant=inject ;;
    *[Oo][Ss][Mm]0[Ss][Ii][Ss]*|*[Ff][Oo][Rr][Kk]*) variant=fork ;;
    *[Kk][Oo][Ww][Xx]712*) variant=main ;;
  esac
  status="inactive"; reason=""
  bl=""
  if [ "$have_snap" = 1 ]; then
    while IFS='|' read -r _si _sv _se; do
      [ "$_si" = "$m" ] && { bl="$_si|$_sv|$_se"; break; }
    done < "$SNAP"
  fi
  b_vc=$(echo "$bl" | cut -d'|' -f2); b_en=$(echo "$bl" | cut -d'|' -f3)
  # loaded: it was switched on at boot, so its Zygisk part is in memory now (whatever was switched since). Without a
  # snapshot of this boot that is not known: then one that is switched on and has its zygisk folder in the live
  # folder counts (a fresh install has it only in modules_update until the next boot). The same rule as in pif_pick.sh.
  loaded=$en; [ -d "$MODS/$m/zygisk" ] || loaded=0
  if [ "$have_snap" = 1 ]; then loaded=0; [ "$b_en" = 1 ] && loaded=1; fi
  if [ -f "$MODS/$m/remove" ]; then status="restart"; reason="removed"
  elif [ -f "$UPD/$m/module.prop" ] && { [ -f "$UPD/$m/disable" ] || [ -f "$MODS/$m/disable" ]; } && [ "$b_en" != 1 ]; then
    # installed (or updated) switched off, and it was not running at boot: nothing changes at the next boot
    status="inactive"; reason="disabled"
  elif [ -f "$UPD/$m/module.prop" ]; then
    # Staged: a first install, or an update. The managers copy the new module.prop into the live folder either way, so
    # that file says nothing: it is an update when the module itself is in the live folder (in_place).
    status="restart"; reason="installed"
    if [ "$have_snap" = 1 ]; then [ -n "$bl" ] && in_place "$m" && reason="updated"
    elif in_place "$m"; then reason="updated"
    fi
  elif [ "$have_snap" = 1 ] && [ "$en" = 1 ] && [ -z "$bl" ]; then status="restart"; reason="installed"
  elif [ "$have_snap" = 1 ] && [ "$en" = 1 ] && [ "$b_en" = 0 ]; then status="restart"; reason="enabled"
  elif [ "$have_snap" = 1 ] && [ "$en" = 1 ] && [ -n "$b_vc" ] && [ "$b_vc" != "$vcode" ]; then status="restart"; reason="updated"
  elif [ "$have_snap" = 1 ] && [ "$en" = 0 ] && [ "$b_en" = 1 ]; then status="restart"; reason="disabled"
  elif [ "$en" = 1 ]; then status="active"
  else status="inactive"; reason="disabled"; fi
}

# One PIF_MOD line per installed provider, so several can be installed and the enabled one is visible.
# PIF_MOD=id|name|version|variant|enabled(0/1)|status|reason|versionCode|on after the next boot(0/1)|has a WebUI|has an action|loaded at boot|paused by hot swap
#   The first seven fields keep their place for older readers; "paused" stays the last one (healthcheck.sh reads it there).
clean() { printf '%s' "$1" | tr '|' '/'; }
mods_out=""; conflict=""; n=0
for m in $PIF_IDS; do
  eval_module "$m"
  # switched on from the next boot: no disable marker (live or staged) and not being removed
  want=1; { [ -f "$MODS/$m/disable" ] || [ -f "$UPD/$m/disable" ] || [ -f "$MODS/$m/remove" ]; } && want=0
  # what its own card offers in the manager (installed copy): a WebUI (webroot/index.html) and an action (action.sh).
  # Only what the manager shows counts: PIF Inject sets its action.sh aside as action.sh.old at boot on KernelSU and
  # APatch on purpose (its WebUI has the same fetch), so it has no action there.
  hasweb=0; [ -f "$MODS/$m/webroot/index.html" ] && hasweb=1
  hasact=0; [ -f "$MODS/$m/action.sh" ] && hasact=1
  # paused by pif_pick.sh (both installed, switched by hot swap): loaded but doing nothing. A copy that is only staged
  # (installed since the boot, its live folder holds nothing but module.prop yet) counts by its staged files.
  paused=0
  case "$variant" in
    inject) [ -f "$ADB/pif_script_only" ] && [ -f "$ADB/omk_control/pif_so_ours" ] && paused=1 ;;
    fork)
      _pd="$MODS/$m"; [ -f "$_pd/classes.dex" ] || [ -f "$_pd/classes.dex.omkpause" ] || _pd="$UPD/$m"
      [ -f "$_pd/classes.dex.omkpause" ] && [ ! -f "$_pd/classes.dex" ] && paused=1 ;;
  esac
  # a paused one never asks for a reboot: it does nothing either way. Why a reboot would matter is kept (updated: its
  # new version starts then), and "loaded" says whether it can be switched to without one.
  if [ "$paused" = 1 ] && [ "$want" = 1 ]; then
    [ "$status" = restart ] || reason=""
    status=paused
  fi
  mods_out="$mods_out
PIF_MOD=$(clean "$m")|$(clean "$name")|$(clean "$version")|$variant|$en|$status|$reason|$(clean "$vcode")|$want|$hasweb|$hasact|$loaded|$paused"
  if [ "$en" = 1 ] && [ "$paused" = 0 ]; then n=$((n+1)); conflict="$conflict $m"; fi
done
[ "$n" -lt 2 ] && conflict=""
conflict=$(echo $conflict)

# The one to summarise: an enabled one if there is one.
PID=$(pick)
status="missing"; reason=""; name=""; version=""; vcode=""; author=""; variant=""; en=0
[ -n "$PID" ] && eval_module "$PID"

# Zygisk backend: the same detection as RKP-Mfr-Auto-Match (its post-fs-data.sh). A module that merely uses Zygisk
# (it ships a zygisk/ folder, like HMA-OSS) is not a backend, and a name containing "zygisk" alone proves nothing.
# name= of a module.prop into $MN: no carriage returns, no spaces or tabs around it (built-ins only, see the top)
mnamev() {
  MN=""
  [ -f "$1/module.prop" ] || return 1
  { while IFS= read -r _l || [ -n "$_l" ]; do
      case "$_l" in
        [Nn][Aa][Mm][Ee]=*)
          MN=${_l#*=}
          while :; do case "$MN" in *"$_CR"*) MN=${MN%%"$_CR"*}${MN#*"$_CR"} ;; *) break ;; esac; done
          while :; do case "$MN" in " "*|"$_TAB"*) MN=${MN#?} ;; *) break ;; esac; done
          while :; do case "$MN" in *" "|*"$_TAB") MN=${MN%?} ;; *) break ;; esac; done
          return 0 ;;
      esac
    done < "$1/module.prop"; } 2>/dev/null
  return 0
}
mprop_name() { mnamev "$1" || return 1; [ -n "$MN" ] && printf '%s\n' "$MN"; return 0; }
ZY_KNOWN="rezygisk zygisksu brezygisk BreZygisk neozygisk nyazygisk yukizygisk nextzygisk NextZygisk"
zy_label() { case "$1" in rezygisk) echo ReZygisk ;; zygisksu) echo "Zygisk Next" ;; brezygisk|BreZygisk) echo BreZygisk ;; neozygisk) echo NeoZygisk ;; nyazygisk) echo NyaZygisk ;; yukizygisk) echo YukiZygisk ;; *) echo NextZygisk ;; esac; }
detect_zygisk_backend() {
  KSUD=""; KSUDIR="$ADB/ksu"
  for _k in "$ADB/ksud" "$KSUDIR/bin/ksud"; do [ -x "$_k" ] && { KSUD="$_k"; break; }; done
  # 1. Built-in NyaZygisk in SukiSU Nova
  if [ -x "$KSUD" ] && [ ! -f "$KSUDIR/zygisk.json" ] && [ ! -f "$KSUDIR/bin/folkzygisk" ]; then
    zs=$("$KSUD" zygisk status 2>/dev/null)
    if printf '%s\n' "$zs" | grep -qiE '"(enabled|fully_active|zygote_injected)"[[:space:]]*:[[:space:]]*true|^[[:space:]]*(enabled|active)[[:space:]]*:[[:space:]]*(true|yes|on|1)([^A-Za-z0-9_]|$)'; then
      echo "NyaZygisk (built-in)"; return
    fi
  fi
  # 2. Known external providers (the name from module.prop, so forks show right)
  for id in $ZY_KNOWN; do
    d="$MODS/$id"
    if [ -d "$d" ] && [ ! -f "$d/disable" ] && [ ! -f "$d/remove" ]; then
      mn=$(mprop_name "$d"); echo "${mn:-$(zy_label "$id")}"; return
    fi
  done
  # 3. Built-in Magisk Zygisk
  if command -v magisk >/dev/null 2>&1; then
    zv=$(magisk --sqlite "SELECT value FROM settings WHERE key='zygisk';" 2>/dev/null | sed 's/.*=//')
    [ "$zv" = 1 ] && { echo "Magisk Zygisk"; return; }
  fi
  # 4. Built-in FolkZygisk in FinaSU
  if [ -f "$KSUDIR/zygisk.json" ] && grep -qE '"enabled"[[:space:]]*:[[:space:]]*true' "$KSUDIR/zygisk.json" 2>/dev/null; then
    echo "FolkZygisk (built-in)"; return
  fi
  # 5. Built-in YukiZygisk in YukiSU
  if [ -x "$KSUD" ]; then
    yz=$("$KSUD" yzctl status --json 2>/dev/null)
    if printf '%s\n' "$yz" | grep -qiE '"(enabled|feature_enabled|injected)"[[:space:]]*:[[:space:]]*true|"zygote"[[:space:]]*:[[:space:]]*"injected"'; then
      echo "YukiZygisk (built-in)"; return
    fi
  fi
  if [ -f "$KSUDIR/yukizygisk/yzconfig.json" ] && grep -qE '"enabled"[[:space:]]*:[[:space:]]*true' "$KSUDIR/yukizygisk/yzconfig.json" 2>/dev/null; then
    echo "YukiZygisk (built-in)"; return
  fi
  # 6. Any other enabled module that ships a Zygisk library or daemon (modules with a zygisk/ folder are users, skipped)
  for d in "$MODS"/*; do
    [ -d "$d" ] || continue
    [ -f "$d/disable" ] && continue
    [ -f "$d/remove" ] && continue
    [ -d "$d/zygisk" ] && continue
    bn="${d##*/}"
    mnamev "$d"; mn=$MN
    for f in "$d"/lib64/libzygisk*.so "$d"/lib/libzygisk*.so "$d"/bin/*zygisk* "$d"/zygiskd; do
      [ -f "$f" ] && { echo "${mn:-$bn}"; return; }
    done
    case "$bn $mn" in
      *[Ll][Ss][Pp][Oo][Ss][Ee][Dd]*|*[Ss][Hh][Aa][Mm][Ii][Kk][Oo]*|*[Aa][Ss][Ss][Ii][Ss][Tt][Aa][Nn][Tt]*|*[Vv][Ee][Cc][Tt][Oo][Rr]*) ;;
      *[Zz][Yy][Gg][Ii][Ss][Kk]*) echo "${mn:-$bn}"; return ;;
    esac
  done
  # 7. A provider daemon running outside the modules folder
  for proc in zygiskd zygiskd64 zygiskd32 zn-daemon folkzygisk nyazygiskd yukizygiskd; do
    pidof "$proc" >/dev/null 2>&1 && { echo "Zygisk (active)"; return; }
  done
  echo ""
}

zname=$(detect_zygisk_backend); zstate="missing"; zen=0
if [ -n "$zname" ]; then zstate="found"; zen=1
else
  # Installed but switched off: a known provider that is disabled or being removed.
  for id in $ZY_KNOWN; do
    d="$MODS/$id"
    if [ -d "$d" ]; then mn=$(mprop_name "$d"); zname="${mn:-$(zy_label "$id")}"; break; fi
  done
  [ -n "$zname" ] && zstate="found"
fi

echo "PIF_STATUS=$status"
echo "PIF_REASON=$reason"
echo "PIF_ID=$PID"
echo "PIF_NAME=$name"
echo "PIF_VERSION=$version"
echo "PIF_VERSION_CODE=$vcode"
echo "PIF_AUTHOR=$author"
echo "PIF_VARIANT=$variant"
echo "PIF_ENABLED=$en"
echo "PIF_CONFLICT=$conflict"
echo "PIF_PICK=$PICKED"
# PIF's configured security patch, when it is a plain date (YYYY-MM-DD): the Trust tab offers it as a preset. Only the
# active provider (PID, the same one the rest of this check reports as in use) is looked at, plus the global override, so
# a disabled, removed or second provider's config is never read. A provider keeps spoof values in a prop file
# (SECURITY_PATCH=2026-11-05, current forks) or, on older builds, a json ("SECURITY_PATCH": "2026-11-05"). More than one
# such file can linger (a bundled default, or an old custom.pif a later fetch has replaced), so the newest one wins: that
# is the config a fetch or apply last wrote, and a stale leftover with an older date loses. A "no"/empty/encoded value
# matches nothing, so the preset simply stays hidden.
pp=""; pp_src=""
set --
if [ -n "$PID" ] && [ "$en" = 1 ]; then
  for _d in "$MODS/$PID" "$UPD/$PID"; do
    for _f in "$_d/custom.pif.prop" "$_d/custom.pif.json" "$_d/custom.pif" "$_d/pif.json" "$_d/pif.prop" "$_d/pif.custom"; do
      [ -f "$_f" ] && set -- "$@" "$_f"
    done
  done
fi
for _f in "$ADB/custom.pif.prop" "$ADB/custom.pif.json" "$ADB/custom.pif" "$ADB/pif.json" "$ADB/pif.prop" "$ADB/pif.custom"; do
  [ -f "$_f" ] && set -- "$@" "$_f"
done
if [ $# -gt 0 ]; then
  _nl=$(printf '\n_'); _nl=${_nl%_}
  _oifs=$IFS; IFS=$_nl
  for _f in $(ls -t -- "$@" 2>/dev/null); do
    _v=$(sed -n -e '/^[[:space:]]*#/d' \
      -e 's/^[Ss][Ee][Cc][Uu][Rr][Ii][Tt][Yy]_[Pp][Aa][Tt][Cc][Hh][^0-9]*\([0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\).*/\1/p' \
      -e 's/.*[^A-Za-z0-9_][Ss][Ee][Cc][Uu][Rr][Ii][Tt][Yy]_[Pp][Aa][Tt][Cc][Hh][^0-9]*\([0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\).*/\1/p' \
      "$_f" 2>/dev/null | head -n 1)
    case "$_v" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) pp="$_v"; pp_src="$_f"; break ;; esac
  done
  IFS=$_oifs
fi
echo "PIF_PATCH=$pp"
# Which file that date came from, so a wrong/stale patch is easy to trace in the debug log. A path only, never contents.
echo "PIF_PATCH_SRC=$pp_src"
MGR=$(mgr); keep2=0; case "$MGR" in ksu|apatch) keep2=1 ;; esac
echo "PIF_MGR=$MGR"
echo "PIF_KEEP2=$keep2"
[ -n "$mods_out" ] && printf '%s\n' "$mods_out" | sed '/^$/d'
echo "ZYGISK_STATE=$zstate"
echo "ZYGISK_NAME=$zname"
echo "ZYGISK_ENABLED=$zen"
exit 0
