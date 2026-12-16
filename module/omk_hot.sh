#!/system/bin/sh
# Run by KernelSU right after a hot install (the module went live with no reboot).
# ksud has already swapped the new files into place; restart what needs them, do any
# deferred keystore-engine swap, then refresh the module card.
MODDIR=${0%/*}
HOME_DIR=/data/adb/omk_control
# (Re)start the new-app monitor so the fresh version runs without a reboot.
[ -f "$MODDIR/autotarget.sh" ] && sh "$MODDIR/autotarget.sh" restart >/dev/null 2>&1
# The boot part of the Play Integrity provider update guard (pif_guard.sh); the monitor's first look records the state.
[ -f "$MODDIR/pif_guard.sh" ] && sh "$MODDIR/pif_guard.sh" install >/dev/null 2>&1
# Deferred keystore-engine replace: download + install the original OhMyKeymint, then
# switch the other injector off. The installer recorded the choice in .hot_tee.
if [ "$(cat "$HOME_DIR/.hot_tee" 2>/dev/null)" = replace ] && [ -f "$MODDIR/tee_setup.sh" ]; then
  sh "$MODDIR/tee_setup.sh" replace > "$HOME_DIR/tee_setup.result" 2>&1
fi
rm -f "$HOME_DIR/.hot_tee"
# ksud swapped in a fresh folder: while linked to the Oh My Keymint card our files must be in "webui" (not "webroot") and
# the card's link points there. Done now instead of at the next boot, so the update is complete without a reboot.
[ -f "$MODDIR/link.sh" ] && sh "$MODDIR/link.sh" sync >/dev/null 2>&1
# Show the live status on the module card.
[ -f "$MODDIR/status.sh" ] && sh "$MODDIR/status.sh"
