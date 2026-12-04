#!/system/bin/sh
# Early boot (before OhMyKeymint's daemon reads it): if OMK's config.toml went missing — e.g. after switching the
# OMK module between the stock and patched (omk-sbh) builds — put the user's backed-up config back, so the secret
# seeds, keybox and targets survive the swap. This is a no-op when the config is present (it never overwrites a live
# config) or when there is no backup. The backup is taken by sbhide.sh before each Hide StrongBox apply/revert.
MODDIR="${0%/*}"
[ -f "$MODDIR/sbhide.sh" ] && sh "$MODDIR/sbhide.sh" restore-config >/dev/null 2>&1
# Hide StrongBox checks 1-2: bind the blanked StrongBox files over the real ones now, before system_server and the
# VINTF readers start, so the feature/HAL are not seen. No-op unless Hide StrongBox is on. (KernelSU's own module
# mount does not reliably cover these /vendor files, so we mount them ourselves.)
[ -f "$MODDIR/sbhide.sh" ] && sh "$MODDIR/sbhide.sh" mount-overlay >/dev/null 2>&1
exit 0
