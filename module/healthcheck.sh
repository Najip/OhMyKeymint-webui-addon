#!/system/bin/sh
# Health check of the Oh My Keymint setup (not a Play Integrity check): the Health check button on the Main tab of the
# WebUI runs it (and the Action button on the module card, in builds that have it: extras/action.sh).
# Each line is one test: ✅ passed, ⚠️ works but worth a look, ❌ failed, ➖ not used / for information. 13 tests.
# HC_CANCEL=<file>: stop before the next test once that file exists.
# HC_ONLY=<n>: only test n (1-13).
# HC_ROWS=1: also print one machine line per test for the Health card on the Main tab:
#   @@ROW|<ok|warn|bad|info>|<code or ->|<key>|<fix or ->|<arg>|<text>
#   key: which result (the WebUI shows its own translated text for it), fix: what its button does, arg: names/ids for it.
#
# Fixes (the buttons on the Health card), each prints FIX=ok or FIX=<why not>:
#   fix omk-on           switch Oh My Keymint back on (it is never switched off by us)
#   fix tee-off ID       switch off another keystore injector (tee_setup.sh; nothing is removed)
#   fix pif-keep ID      keep this Play Integrity provider on, switch off the other enabled ones
#   fix rkp-apply        RKP-Mfr-Auto-Match's Hot Apply: it reads the keybox again and applies its manufacturer
#   fix rkp-sync         the same, after every keybox change in the WebUI (FIX=skip when RKP is not there or off)
#   fix guard-fix        remove the settings the original OMK rejects from injector.toml (omk_guard.sh; backup first,
#                        then OMK's injector, Play Store and Play services restart)
#   fix pg-deploy        put the Play Integrity update guard in place and in step (pif_guard.sh deploy: its boot script,
#                        a look that repairs an update made in the manager and records the state, the monitor);
#                        FIX_MSG names the providers it kept or switched off again
#   fix undo             switch back on what these fixes switched off (until the reboot; then they are in effect)
# "Switch off" is the module manager's own toggle (an empty "disable" file). What a fix changed is listed in
# CHANGES ("off <id>" / "on <id>" lines) for Undo and for the "changes need a reboot" bar; service.sh empties it at boot.
ADB="${OMK_TEST_ADB:-/data/adb}"
MODS="$ADB/modules"
# this module's folder, however the manager started the script
D="${0%/*}"; [ "$D" = "$0" ] && D=.
[ -f "$D/omk_check.sh" ] || D="$MODS/omk_control"
CFGDIR="${OMK_TEST_CFG:-/data/misc/keystore/omk}"
DL_JAR="${DL_JAR:-$D/bin/dl.jar}"
DL_APP="${DL_APP:-/system/bin/app_process}"
CHANGES="$ADB/omk_control/health_changes"
# RKP-Mfr-Auto-Match's own script, started the way its WebUI starts it (the root manager's busybox sh when there is one)
RKPD="$MODS/rkp_mfr_auto"
# the manufacturer it applied last (boot or Hot Apply): in RKP's own folder, or loose in /data/adb on RKP versions before it
RKP_APPLIED="$ADB/rkp_mfr_auto/state/mfr"; [ -d "$ADB/rkp_mfr_auto/state" ] || RKP_APPLIED="$ADB/rkp_mfr_auto.mfr"
rkp_run() {
  for _b in /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/magisk/busybox; do
    [ -x "$_b" ] && [ -z "$OMK_TEST_ADB" ] && { "$_b" sh "$RKPD/post-fs-data.sh" "$@"; return; }
  done
  sh "$RKPD/post-fs-data.sh" "$@"
}
rkp_on() { [ -f "$RKPD/post-fs-data.sh" ] && [ ! -f "$RKPD/disable" ] && [ ! -f "$RKPD/remove" ]; }
# modules a fix never switches off
KEEP_IDS=" oh_my_keymint omk_control rkp_mfr_auto "

if [ "$1" = fix ]; then
  safe_id() { case "$1" in ''|*[!A-Za-z0-9._-]*) return 1 ;; esac; case "$KEEP_IDS" in *" $1 "*) return 1 ;; esac; [ -d "$MODS/$1" ]; }
  note_off() { mkdir -p "$ADB/omk_control"; grep -qx "off $1" "$CHANGES" 2>/dev/null || echo "off $1" >> "$CHANGES"; }
  # switch a module back on: drop its "disable" flag (the paths are guarded so an empty name can never reach /)
  flag_on() { rm -f -- "${MODS:?}/${1:?}/disable"; }
  case "$2" in
    omk-on)
      [ -d "$MODS/oh_my_keymint" ] || { echo "FIX=missing"; exit 1; }
      flag_on oh_my_keymint && { grep -qx "on oh_my_keymint" "$CHANGES" 2>/dev/null || echo "on oh_my_keymint" >> "$CHANGES"; echo "FIX=ok"; } ;;
    tee-off)
      safe_id "$3" || { echo "FIX=bad id"; exit 1; }
      r=$(sh "$D/tee_setup.sh" disable "$3" 2>&1)
      case "$r" in *TEE_DISABLED=[1-9]*) note_off "$3"; echo "FIX=ok" ;; *) echo "FIX=failed: $(printf '%s' "$r" | tail -n 1)"; exit 1 ;; esac ;;
    pif-keep)
      keep=$3; n=0
      # only the providers pif_check.sh lists as enabled; the kept one must be one of them
      list=$(sh "$D/pif_check.sh" 2>/dev/null | grep -v '^PIF_MOD=.*|1$' | sed -n 's/^PIF_MOD=\([^|]*\)|[^|]*|[^|]*|[^|]*|1|.*/\1/p')
      printf '%s\n' "$list" | grep -qx "$keep" || { echo "FIX=not an enabled provider"; exit 1; }
      for id in $list; do
        [ "$id" = "$keep" ] && continue
        safe_id "$id" || continue
        : > "$MODS/$id/disable" && note_off "$id" && n=$((n + 1))
      done
      echo "FIX_COUNT=$n"; echo "FIX=ok" ;;
    undo)
      n=0
      if [ -f "$CHANGES" ]; then
        while read -r what id; do
          [ "$what" = off ] && safe_id "$id" && flag_on "$id" && n=$((n + 1))
        done < "$CHANGES"
        # Tricky Addon goes off together with Tricky Store (tee_setup.sh): back on with it
        grep -q '^off .*tricky' "$CHANGES" && [ -d "$MODS/tricky_store_addon" ] && flag_on tricky_store_addon
        grep '^on ' "$CHANGES" > "$CHANGES.tmp"; mv -f "$CHANGES.tmp" "$CHANGES"
        [ -s "$CHANGES" ] || : > "$CHANGES"
      fi
      echo "FIX_COUNT=$n"; echo "FIX=ok" ;;
    rkp-apply)
      rkp_on || { echo "FIX=RKP-Mfr-Auto-Match is not installed or switched off"; exit 1; }
      r=$(rkp_run --hot-apply 2>&1); rc=$?
      echo "FIX_MSG=$(printf '%s' "$r" | tail -n 1)"
      if [ "$rc" = 0 ]; then echo "FIX=ok"; else echo "FIX=failed: $(printf '%s' "$r" | tail -n 1)"; exit 1; fi ;;
    guard-fix)
      r=$(sh "$D/omk_guard.sh" fix 2>&1)
      case "$r" in *GUARD_RESULT=ok*) echo "FIX_MSG=$(printf '%s\n' "$r" | sed -n 's/^GUARD_FIXED=//p')"; echo "FIX=ok" ;;
        *) echo "FIX=failed: $(printf '%s\n' "$r" | sed -n 's/^GUARD_RESULT=//p')"; exit 1 ;; esac ;;
    pg-deploy)
      r=$(sh "$D/pif_guard.sh" deploy 2>&1)
      case "$r" in
        *GUARD_RESULT=ok*|*GUARD_RESULT=busy*)
          names=""
          for id in $(printf '%s\n' "$r" | sed -n -e 's/^GUARD_KEPT=//p' -e 's/^GUARD_OFF=//p'); do
            n=$(sed -n 's/^name=//p' "$MODS/$id/module.prop" 2>/dev/null | head -n 1 | tr -d '\r')
            case ", $names, " in *", ${n:-$id}, "*) ;; *) names="$names${names:+, }${n:-$id}" ;; esac
          done
          echo "FIX_MSG=$names"; echo "FIX=ok" ;;
        *GUARD_RESULT=held*) echo "FIX=this addon is installing a provider right now, try again in a moment"; exit 1 ;;
        *) echo "FIX=failed: $(printf '%s\n' "$r" | tail -n 1)"; exit 1 ;;
      esac ;;
    rkp-sync)
      rkp_on || { echo "FIX=skip"; exit 0; }
      r=$(rkp_run --hot-apply 2>&1) && { echo "FIX_MSG=$(printf '%s' "$r" | tail -n 1)"; echo "FIX=ok"; } || { echo "FIX=failed"; exit 1; } ;;
    *) echo "FIX=unknown fix"; exit 2 ;;
  esac
  exit 0
fi

# One result line per second, so the checks show up one by one.
# A longer line can ask for more reading time before the next one (PACE_NEXT, e.g. 2.5 after the StrongBox line).
STEP_SECS="${HC_STEP:-${OMK_TEST_STEP:-1}}"   # HC_STEP=0: no pause (the Health tab when the WebUI opens, and one row's refresh)
PACE_NEXT=""
pace() {
  if [ -n "$HC_CANCEL" ] && [ -f "$HC_CANCEL" ]; then echo ""; echo "Cancelled."; exit 130; fi
  # the Health tab (HC_ROWS) keeps an even pace: no longer pause after the StrongBox line there
  _s="${PACE_NEXT:-$STEP_SECS}"; PACE_NEXT=""; [ -n "$HC_ROWS" ] && _s=$STEP_SECS
  case "$STEP_SECS" in ''|0|0.0|0.00) return 0 ;; esac
  sleep "$_s" 2>/dev/null || sleep "${_s%%.*}" 2>/dev/null || sleep 1   # whole seconds if half seconds are not supported
  return 0
}
pass=0; warn=0; failc=0
# R KEY [FIX] [ARG]: what the next result line is, for the Health card (HC_ROWS=1)
RK=""; RF=""; RA=""
R() { RK=$1; RF=${2:--}; RA=$3; }
row() { [ -n "$HC_ROWS" ] && printf '@@ROW|%s|%s|%s|%s|%s|%s\n' "$1" "$2" "${RK:--}" "${RF:--}" "$RA" "$3"; RK=""; RF=""; RA=""; return 0; }
ok()   { pace; echo "✅ $1"; pass=$((pass + 1)); row ok - "$1"; }
wrn()  { pace; echo "⚠️ $1"; warn=$((warn + 1)); row warn - "$1"; }
# Help for a code: problems of Oh My Keymint itself point to OMK's own FAQ (by qwq233), the rest to our troubleshooting page.
help_url() {
  case "$1" in
    HC-01) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#how-should-i-install-omk" ;;
    HC-02) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-happens-if-i-disable-or-uninstall-omk" ;;
    HC-03) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-should-i-check-first-when-omk-appears-not-to-work" ;;
    HC-04) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#where-are-the-active-settings" ;;
    HC-05) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#where-are-the-active-settings" ;;
    HC-06) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid" ;;
    HC-07) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid" ;;
    HC-08) echo "https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#can-i-use-omk-with-other-root-or-keystore-modules" ;;
    *) echo "https://github.com/Najip/OhMyKeymint-webui-addon/blob/main/docs/troubleshooting.md#$(printf '%s' "$1" | tr 'A-Z' 'a-z')" ;;
  esac
}
# bad CODE "text": a failed check, with its error code; the help links for all codes are printed at the end
HELP_CODES=""
bad()  { pace; echo "❌ $2 [$1]"; failc=$((failc + 1)); HELP_CODES="$HELP_CODES $1"; row bad "$1" "$2"; }
# wrnc CODE "text": worth a look, with a code for its help link
wrnc() { pace; echo "⚠️ $2 [$1]"; warn=$((warn + 1)); HELP_CODES="$HELP_CODES $1"; row warn "$1" "$2"; }
info() { pace; echo "➖ $1"; row info - "$1"; }
# names inside a row argument: no field or list separators
clean() { printf '%s' "$1" | tr -d '|;=\r\n'; }
# HC_ONLY=<n>: run only test n (one row's refresh on the Health tab)
want() { [ -z "$HC_ONLY" ] || [ "$HC_ONLY" = "$1" ]; }
# kv KEY TEXT: the value of the first "KEY=" line in TEXT. Built-ins only: it is called for every field of every
# script's answer, and a sed | head pipeline each time was two processes per field.
_NL='
'
kv() {
  _t=$2
  while [ -n "$_t" ]; do
    _ln=${_t%%"$_NL"*}
    case "$_ln" in "$1="*) printf '%s\n' "${_ln#"$1="}"; return 0 ;; esac
    case "$_t" in *"$_NL"*) _t=${_t#*"$_NL"} ;; *) return 0 ;; esac
  done
  return 0
}
# a keybox file that looks complete (never printed: only checked)
kb_ok() { [ -s "$1" ] && grep -q '<Keybox' "$1" 2>/dev/null && grep -q 'BEGIN CERTIFICATE' "$1" 2>/dev/null && grep -qi 'PRIVATE KEY' "$1" 2>/dev/null; }

echo "OhMyKeymint-webui-addon: health check"
echo "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
echo ""
echo "Checking..."

OMK=$(sh "$D/omk_check.sh" 2>/dev/null)
st=$(kv OMK_STATE "$OMK"); status=$(kv OMK_STATUS "$OMK"); reason=$(kv OMK_REASON "$OMK"); ver=$(kv OMK_VERSION "$OMK")

# 1. OhMyKeymint installed, and the original one
if want 1; then
case "$st" in
  ok)         R omk.ok - "$(clean "$ver")"; ok "OhMyKeymint $ver is installed (original by qwq233)" ;;
  # a fork (or an unverifiable OMK) is a variant of OMK, not a problem: information only
  unverified) R omk.unverified - "$(clean "$ver")"; info "OhMyKeymint $ver is installed, but it has no update link to check it is the original" ;;
  fork)       R omk.fork - "$(clean "$ver")"; info "An OhMyKeymint fork is installed ($ver): fine to use; this addon is made for the original" ;;
  *)          R omk.missing omk-install; bad HC-01 "OhMyKeymint is not installed (install it from the Main tab)" ;;
esac

fi

# 2. running
if want 2; then
if [ "$st" != missing ] && [ -n "$st" ]; then
  case "$status" in
    active)  R run.ok; ok "OhMyKeymint is running" ;;
    restart) R run.restart reboot; wrn "OhMyKeymint was just installed or updated: it starts after a reboot" ;;
    inactive)
      if [ "$reason" = disabled ]; then R run.disabled omk-on; bad HC-02 "OhMyKeymint is switched off in the module manager"
      else R run.stopped reboot; bad HC-03 "OhMyKeymint is switched on but its service is not running (reboot, or check the module)"; fi ;;
    *)       if [ "$reason" = noconfig ]; then R run.noconfig reboot; bad HC-04 "OhMyKeymint has not created its config yet (it does on its first start)"
             else R run.other - "$(clean "${status:-unknown}")"; wrn "OhMyKeymint state: ${status:-unknown}"; fi ;;
  esac
else R run.na; info "Not running: OhMyKeymint is not installed"
fi

fi

# 3. config files
if want 3; then
if [ -r "$CFGDIR/config.toml" ] && [ -r "$CFGDIR/injector.toml" ]; then R cfg.ok; ok "Config files are there (config.toml, injector.toml)"
elif [ -d "$CFGDIR" ]; then R cfg.missing reboot; bad HC-05 "A config file is missing in $CFGDIR"
else R cfg.none; info "No OhMyKeymint config folder yet"; fi

fi

# 4. TEE keybox
if want 4; then
if kb_ok "$CFGDIR/keybox.xml"; then R tee.ok; ok "TEE keybox is set and looks complete"
elif [ -e "$CFGDIR/keybox.xml" ]; then R tee.bad keybox; bad HC-06 "TEE keybox file looks incomplete (import it again on the Keybox tab)"
else R tee.none keybox; wrn "No TEE keybox yet: OhMyKeymint uses its bundled template (import one on the Keybox tab)"; fi

fi

# 5. StrongBox keybox (optional). Only a check when there is one: most people have none, and "not set, optional" on
# every run told them nothing. Without the file nothing is printed, counted or waited for. The Health tab still gets
# its row for this place (the rows are known by their position) and does not draw it (sb.none).
if want 5; then
if [ -e "$CFGDIR/keybox_strongbox.xml" ]; then
  if kb_ok "$CFGDIR/keybox_strongbox.xml"; then
    R sb.ok; ok "StrongBox keybox is set and looks complete 💪🏼 Apps that ask for StrongBox by name get it too."
    echo "   Not a promise for detectors: apps like Duck Detector also check that its chain really is a StrongBox one."
    PACE_NEXT=2.5   # the StrongBox line is long: more time to read it before the next check
  else R sb.bad keybox; bad HC-07 "StrongBox keybox file looks incomplete (import it again, or remove it to follow TEE)"; fi
else R sb.none; row info - "StrongBox keybox not set (optional)"; fi

fi

# 6. only one keystore injector: no other engine and no keybox module switched on (the same list as the WebUI's startup
#    check, which locks editing while any is on and sends you here to switch them off)
if want 6; then
SCAN=$(sh "$D/tee_setup.sh" scan 2>/dev/null)
others=$(printf '%s\n' "$SCAN" | sed -n -e 's/^TEE_OTHER=[^|]*|\([^|]*\)|[^|]*|1$/\1/p' -e 's/^TEE_KB=[^|]*|\([^|]*\)|[^|]*|1$/\1/p' | tr '\n' ',' | sed 's/,$//; s/,/, /g')
# id=name;id=name for the "Switch off" buttons
oarg=$(printf '%s\n' "$SCAN" | sed -n -e 's/^TEE_OTHER=\([^|]*\)|\([^|]*\)|[^|]*|1$/\1 \2/p' -e 's/^TEE_KB=\([^|]*\)|\([^|]*\)|[^|]*|1$/\1 \2/p' | while read -r i n; do printf '%s=%s;' "$i" "$(clean "$n")"; done)
if [ -n "$others" ]; then R inj.bad tee-off "${oarg%;}"; bad HC-08 "Another keystore injector or keybox module is switched on: $others (switch it off in the WebUI Health check)"
else R inj.ok; ok "No other keystore injector or keybox module is switched on"; fi

fi

# 7. one Play Integrity provider
if want 7; then
PIF=$(sh "$D/pif_check.sh" 2>/dev/null)
# on and not paused by hot swap (pif_pick.sh: loaded, but doing nothing)
PIF=$(printf '%s\n' "$PIF" | grep -v '^PIF_MOD=.*|1$')
pon=$(printf '%s\n' "$PIF" | grep -c '^PIF_MOD=[^|]*|[^|]*|[^|]*|[^|]*|1|')
pall=$(printf '%s\n' "$PIF" | grep -c '^PIF_MOD=')
parg=$(printf '%s\n' "$PIF" | sed -n 's/^PIF_MOD=\([^|]*\)|\([^|]*\)|\([^|]*\)|[^|]*|1|.*/\1 \2 \3/p' | while read -r i n v; do printf '%s=%s;' "$i" "$(clean "$n $v")"; done)
if [ "$pon" -gt 1 ]; then R pif.multi pif-pick "${parg%;}"; bad HC-11 "$pon Play Integrity providers are switched on: keep one (they fight over the same settings)"
elif [ "$pon" = 1 ]; then R pif.ok - "${parg%;}"; ok "One Play Integrity provider is on: $(printf '%s' "${parg%;}" | sed 's/^[^=]*=//')"
elif [ "$pall" -gt 0 ]; then R pif.off pif; wrn "A Play Integrity provider is installed but switched off"
else R pif.none pif; info "No Play Integrity provider installed (see the Play Integrity card)"; fi

fi

# 8. this WebUI on the OhMyKeymint card
if want 8; then
LK=$(sh "$D/link.sh" 2>/dev/null)
case "$(kv LINK_KIND "$LK")" in
  ours)   R link.ours; ok "This WebUI opens from the OhMyKeymint card" ;;
  tricky) R link.tricky; info "The OhMyKeymint card opens Tricky Addon's WebUI (this one is on its own card)" ;;
  *)      R link.own; info "This WebUI is on its own card only" ;;
esac

fi

# 9. downloader for updates and installs
if want 9; then
if [ -f "$DL_JAR" ] && [ -x "$DL_APP" ]; then R dl.ok; ok "Built-in downloader is ready (updates and installs work without curl)"
elif command -v curl >/dev/null 2>&1; then R dl.curl updates; wrn "Built-in downloader missing, curl is used instead (flash the latest zip to fix)"
else R dl.bad updates; bad HC-09 "Built-in downloader missing (flash the latest zip): updates and installs cannot download"; fi

fi

# 10. module files
if want 10; then
# The WebUI folder is "webroot", or "webui" while it is linked to the OhMyKeymint card (so this card shows no second
# WebUI button); either one counts.
web=webroot; [ -f "$D/webroot/index.html" ] || { [ -f "$D/webui/index.html" ] && web=webui; }
missing=""
for f in $web/index.html $web/app.js omk_check.sh omk_guard.sh link.sh status.sh tee_setup.sh selfupdate.sh; do [ -e "$D/$f" ] || missing="$missing $f"; done
if [ -z "$missing" ]; then R files.ok; ok "Module files are complete"; else R files.bad updates "$(clean "$missing")"; bad HC-10 "Module files missing:$missing (flash the zip again)"; fi

fi

# 11. recommended pair: RKP-Mfr-Auto-Match, and when it is there, what it reports (its own --status)
if want 11; then
case "$(kv MFR_STATE "$OMK")" in
  installed|disabled|error)
    mv=$(kv MFR_VERSION "$OMK")
    RS=""; rkp_on && RS=$(rkp_run --status 2>/dev/null)
    applied=$(head -n 1 "$RKP_APPLIED" 2>/dev/null); mism=$(kv PROP_MISMATCH "$RS")
    mfr=$(kv RKP_MFR "$RS"); kbp=$(kv KEYBOX_PATH "$RS")
    if [ -f "$RKPD/disable" ]; then R rkp.off rkp-ui; wrn "RKP-Mfr-Auto-Match is installed but switched off"
    elif [ -z "$RS" ]; then R rkp.ok0 rkp-ui "$(clean "$mv")"; ok "RKP-Mfr-Auto-Match $mv is installed (recommended pair)"
    elif [ -z "$(kv ZYGISK_BACKEND "$RS")" ] || [ "$(kv ZYGISK_BACKEND "$RS")" = missing ]; then R rkp.zygisk rkp-ui; wrn "RKP-Mfr-Auto-Match needs Zygisk (Zygisk Next, ReZygisk or NeoZygisk), none is on"
    elif [ -z "$kbp" ] || [ "$kbp" = none ]; then
      # OMK has a keybox but RKP saw none: it has not looked again since the keybox came (Hot Apply makes it)
      if kb_ok "$CFGDIR/keybox.xml"; then R rkp.nokb rkp-apply; else R rkp.nokb keybox; fi
      wrn "RKP-Mfr-Auto-Match finds no keybox to match"
    elif [ "$(kv IS_RKP "$RS")" != 1 ]; then R rkp.nonrkp rkp-ui; info "RKP-Mfr-Auto-Match: the keybox is not an RKP one, so there is nothing to match"
    elif [ -z "$mfr" ] || [ "$mfr" = none ]; then R rkp.nomap rkp-ui; info "RKP-Mfr-Auto-Match: the keybox names no manufacturer"
    elif [ "$(kv PENDING_REBOOT "$RS")" = 1 ]; then
      # RKP itself asks for one: a new Zygisk library or a Zygisk setting (a keybox change never needs it)
      R rkp.pending reboot; info "RKP-Mfr-Auto-Match is waiting for a reboot (Zygisk part changed)"
    elif { [ -n "$mism" ] || { [ -n "$applied" ] && [ "$applied" != "$mfr" ]; }; }; then
      R rkp.stale rkp-apply "$(clean "$mfr")"; wrn "RKP-Mfr-Auto-Match: the keybox names $mfr, not applied yet (${applied:-nothing} is)"
    else
      # The keybox's RKP certificate may record a boot state other than green (map[8]): Duck Detector warns about it
      # unless RKP's kernel patch is loaded, which makes Duck read green in its own process only.
      vb=$(kv RKP_VB "$RS"); vst=""
      case "$vb" in ''|none|green) ;; *) [ -f "$RKPD/rkpvb_lkm.sh" ] && vst=$(kv RKPVB_STATE "$(sh "$RKPD/rkpvb_lkm.sh" status 2>/dev/null)") ;; esac
      case "$vb" in
        ''|none|green) R rkp.match rkp-ui "$(clean "$mfr")"; ok "RKP-Mfr-Auto-Match: manufacturer props match the keybox ($mfr)" ;;
        *) case "$vst" in
             loaded*) R rkp.matchVb rkp-ui "$(clean "$mfr")"; ok "RKP-Mfr-Auto-Match: manufacturer props match the keybox ($mfr); Duck Detector reads its RKP boot state $vb as green (kernel patch)" ;;
             *) R rkp.vb rkp-vb "$(clean "$vb")"; wrn "RKP-Mfr-Auto-Match: the keybox's RKP certificate records the boot state $vb, which Duck Detector warns about; its kernel patch is not loaded" ;;
           esac ;;
      esac
    fi ;;
  pending)   R rkp.pending reboot; info "RKP-Mfr-Auto-Match is installed and starts after a reboot" ;;
  *)         R rkp.missing rkp-install; info "RKP-Mfr-Auto-Match is not installed (optional, recommended): it makes the manufacturer the apps see match your keybox" ;;
esac

fi

# 12. OMK accepts its injector.toml: one setting the original OMK does not document makes it reject the whole file, and
#     then no app goes through OMK (real attestation: detectors see an unlocked bootloader, Play Integrity BASIC only)
if want 12; then
G=$(sh "$D/omk_guard.sh" check 2>/dev/null)
case "$(kv GUARD_STATE "$G")" in
  ok)       R guard.ok; ok "OhMyKeymint accepts injector.toml (only settings it documents)" ;;
  fixable)  u=$(kv GUARD_UNKNOWN "$G")
            R guard.bad guard-fix "$(clean "$u")"; bad HC-13 "OhMyKeymint rejects injector.toml, so no app goes through it: unknown setting(s) $u (left by a fork?)" ;;
  fork)     R guard.fork; info "An OhMyKeymint fork: its own injector.toml settings are not checked" ;;
  noconfig) R guard.na; info "No injector.toml yet (OhMyKeymint creates it on its first start)" ;;
  *)        R guard.na; info "Not checked: OhMyKeymint is not installed" ;;
esac
fi

# 13. the guard for Play Integrity providers updated in the root manager (pif_guard.sh, technical.md 7.1): its boot script,
#     the monitor that runs it, its record, and no update from the manager waiting for a repair. Like the StrongBox row:
#     with no provider installed nothing is printed or counted (pg.none, not drawn on the Health tab).
if want 13; then
PG=$(sh "$D/pif_guard.sh" status 2>/dev/null)
case "$(kv GUARD_STATE "$PG")" in
  ok)      R pg.ok; ok "Play Integrity update guard is in place (boot script, monitor, record)" ;;
  pending) pa=$(kv GUARD_PENDING_ARG "$PG")
           R pg.pending pg-deploy "$pa"
           bad HC-14 "Updated in the module manager and not repaired yet: $(printf '%s' "$pa" | sed 's/[^;=]*=//g; s/;/, /g') (deploy the guard before you reboot)" ;;
  busy)    R pg.busy; info "A Play Integrity provider is being installed right now (check again in a moment)" ;;
  hook)    R pg.hook pg-deploy; wrnc HC-14 "The Play Integrity update guard's boot script is missing or out of date" ;;
  mon)     R pg.mon pg-deploy; wrnc HC-14 "The Play Integrity update guard's monitor is not running" ;;
  base)    R pg.base pg-deploy; wrnc HC-14 "The Play Integrity update guard has not recorded the providers yet" ;;
  *)       R pg.none; row info - "No Play Integrity provider installed: nothing to guard" ;;
esac
fi

pace
echo ""
echo "Result: $pass passed, $warn to check, $failc failed"
if [ -n "$HELP_CODES" ]; then
  echo ""
  echo "Help for each problem:"
  for c in $HELP_CODES; do echo "  $c: $(help_url "$c")"; done
fi
exit 0
