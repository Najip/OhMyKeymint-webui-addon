#!/system/bin/sh
# Looks for a Play Integrity provider module (PIF Inject / PIF by KOWX712, Play Integrity Fork by osm0sis,
# or a similar one) and for a Zygisk module, and prints KEY=VALUE lines for the WebUI.
#   sh pif_check.sh             print the state
#   sh pif_check.sh snapshot    remember which of these modules are enabled right now
#   sh pif_check.sh snapshot ifnew   same, but only when nothing was remembered since this boot
# A module that was enabled, updated or installed after the boot only takes effect after a restart.
# The snapshot taken at boot is what the current state is compared with.
#
# PIF_STATUS: active | restart | inactive | missing
# PIF_REASON: installed | updated | enabled | disabled | removed | ""   (why a restart is needed, or "disabled")
# PIF_MOD lines (one per installed provider): id|name|version|variant|enabled|status|reason
# PIF_CONFLICT: ids of the providers when more than one is enabled
# PIF_VARIANT: inject (PIF Inject, KOWX712) | main (PIF, KOWX712, no inject) | fork (osm0sis) | other
#   The variant is a guess from the name, author and update link in module.prop; the name and version are shown as they are.

ADB="${OMK_TEST_ADB:-/data/adb}"
MODS="$ADB/modules"; UPD="$ADB/modules_update"
SNAP="$ADB/omk_control/boot_modules.txt"
BOOT=$(cat "${OMK_TEST_BOOTID_FILE:-/proc/sys/kernel/random/boot_id}" 2>/dev/null)

prop() { sed -n "s/^$1=//p" "$2" 2>/dev/null | head -n 1 | tr -d '\r'; }
lower() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }

is_pif() {
  case "$(lower "$1 $2")" in *playintegrity*|*"play integrity"*|*play_integrity*|*play-integrity*) return 0 ;; esac
  return 1
}
is_zygisk() {
  case "$(lower "$1 $2")" in *lsposed*|*shamiko*|*assistant*|*vector*) return 1 ;; *zygisk*) return 0 ;; esac
  return 1
}

# Candidate ids: every module folder (live or pending) that looks like a PIF or a Zygisk module.
ids() {
  for d in "$MODS"/*/ "$UPD"/*/; do
    [ -f "$d/module.prop" ] || continue
    i=$(basename "$d"); f="$d/module.prop"
    n=$(prop name "$f")
    if is_pif "$i" "$n"; then echo "pif $i"; elif is_zygisk "$i" "$n"; then echo "zy $i"; fi
  done | sort -u
}
live_en() { [ -f "$MODS/$1/module.prop" ] && [ ! -f "$MODS/$1/disable" ] && [ ! -f "$MODS/$1/remove" ]; }
file_of() { if [ -f "$UPD/$1/module.prop" ]; then echo "$UPD/$1/module.prop"; elif [ -f "$MODS/$1/module.prop" ]; then echo "$MODS/$1/module.prop"; fi; }

if [ "$1" = "snapshot" ]; then
  if [ "$2" = "ifnew" ] && [ -f "$SNAP" ] && [ "$(sed -n 's/^#boot=//p' "$SNAP" | head -n 1)" = "$BOOT" ]; then exit 0; fi
  mkdir -p "$ADB/omk_control" 2>/dev/null
  {
    echo "#boot=$BOOT"
    ids | while read -r kind i; do
      f=$(file_of "$i"); en=0; live_en "$i" && en=1
      echo "$i|$(prop versionCode "$f")|$en"
    done
  } > "$SNAP.tmp" && mv -f "$SNAP.tmp" "$SNAP"
  exit 0
fi

# Is there a usable snapshot from this boot?
have_snap=0
[ -n "$BOOT" ] && [ -f "$SNAP" ] && [ "$(sed -n 's/^#boot=//p' "$SNAP" | head -n 1)" = "$BOOT" ] && have_snap=1

pick() { # $1 = kind: prefer an enabled one, then a live one, then any
  best=""; rank=9
  for i in $(ids | sed -n "s/^$1 //p"); do
    r=3
    if live_en "$i"; then r=0; elif [ -f "$MODS/$i/module.prop" ]; then r=1; elif [ -f "$UPD/$i/module.prop" ]; then r=2; fi
    [ "$r" -lt "$rank" ] && { best="$i"; rank="$r"; }
  done
  echo "$best"
}

# Work out everything about one module id: sets name, version, vcode, author, variant, en, status, reason.
eval_module() {
  m="$1"; f=$(file_of "$m")
  name=$(prop name "$f"); version=$(prop version "$f"); vcode=$(prop versionCode "$f"); author=$(prop author "$f")
  uj=$(prop updateJson "$f")
  en=0; live_en "$m" && en=1
  variant=other
  case "$(lower "$name $author $uj")" in
    *inject*) variant=inject ;;
    *osm0sis*|*fork*) variant=fork ;;
    *kowx712*) variant=main ;;
  esac
  status="inactive"; reason=""
  bl=""; [ "$have_snap" = 1 ] && bl=$(grep "^$m|" "$SNAP" | head -n 1)
  b_vc=$(echo "$bl" | cut -d'|' -f2); b_en=$(echo "$bl" | cut -d'|' -f3)
  if [ -f "$MODS/$m/remove" ]; then status="restart"; reason="removed"
  elif [ -f "$UPD/$m/module.prop" ]; then
    status="restart"; if [ -f "$MODS/$m/module.prop" ]; then reason="updated"; else reason="installed"; fi
  elif [ "$have_snap" = 1 ] && [ "$en" = 1 ] && [ -z "$bl" ]; then status="restart"; reason="installed"
  elif [ "$have_snap" = 1 ] && [ "$en" = 1 ] && [ "$b_en" = 0 ]; then status="restart"; reason="enabled"
  elif [ "$have_snap" = 1 ] && [ "$en" = 1 ] && [ -n "$b_vc" ] && [ "$b_vc" != "$vcode" ]; then status="restart"; reason="updated"
  elif [ "$have_snap" = 1 ] && [ "$en" = 0 ] && [ "$b_en" = 1 ]; then status="restart"; reason="disabled"
  elif [ "$en" = 1 ]; then status="active"
  else status="inactive"; reason="disabled"; fi
}

# One PIF_MOD line per installed provider, so several can be installed and the enabled one is visible.
# PIF_MOD=id|name|version|variant|enabled(0/1)|status|reason
clean() { printf '%s' "$1" | tr '|' '/'; }
mods_out=""; conflict=""; n=0
for m in $(ids | sed -n 's/^pif //p'); do
  eval_module "$m"
  mods_out="$mods_out
PIF_MOD=$(clean "$m")|$(clean "$name")|$(clean "$version")|$variant|$en|$status|$reason"
  if [ "$en" = 1 ]; then n=$((n+1)); conflict="$conflict $m"; fi
done
[ "$n" -lt 2 ] && conflict=""
conflict=$(echo $conflict)

# The one to summarise: an enabled one if there is one.
PID=$(pick pif)
status="missing"; reason=""; name=""; version=""; vcode=""; author=""; variant=""; en=0
[ -n "$PID" ] && eval_module "$PID"

ZID=$(pick zy); zstate="missing"; zname=""; zen=0
if [ -n "$ZID" ]; then
  zstate="found"; zname=$(prop name "$(file_of "$ZID")"); live_en "$ZID" && zen=1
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
[ -n "$mods_out" ] && printf '%s\n' "$mods_out" | sed '/^$/d'
echo "ZYGISK_STATE=$zstate"
echo "ZYGISK_NAME=$zname"
echo "ZYGISK_ENABLED=$zen"
exit 0
