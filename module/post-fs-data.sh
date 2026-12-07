#!/system/bin/sh
# Early boot (before OhMyKeymint's daemon reads it): if OMK's config.toml went missing - e.g. after switching the
# OMK module between the stock and patched (omk-sbh) builds - restore the user's backed-up config, so the secret
# seeds, keybox and targets survive the swap. No-op when the config is present (it never overwrites a live config)
# or when there is no backup. The backup is taken by strongbox.sh before each omk-sbh swap. This mounts nothing.
MODDIR="${0%/*}"
[ -f "$MODDIR/strongbox.sh" ] && sh "$MODDIR/strongbox.sh" restore-config >/dev/null 2>&1
# Re-apply the SUSFS StrongBox VINTF hide if it was switched on; a no-op when off. Mounts nothing.
[ -f "$MODDIR/strongbox.sh" ] && sh "$MODDIR/strongbox.sh" vintf apply >/dev/null 2>&1
exit 0
