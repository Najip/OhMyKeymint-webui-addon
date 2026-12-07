#!/system/bin/sh
# sbhide_vintf installer (Zygisk). The per-app VINTF hide runs from the companion at app start; nothing is
# mounted at install and no reboot is needed for the module itself (Zygisk does need the app to start fresh).
ui_print "- sbhide VINTF (scoped, Zygisk) - test build"

# Label the replacement fragment like a real vendor vintf file so the target app can read it. The companion
# also copies the context at mount time, so this is just a head start; a failure here is not fatal.
EMPTY="$MODPATH/empty-manifest.xml"
REF=$(ls /vendor/etc/vintf/manifest/*strongbox*.xml 2>/dev/null | head -n1)
if [ -n "$REF" ] && [ -f "$EMPTY" ]; then
  CTX=$(ls -Z "$REF" 2>/dev/null | awk '{print $1}')
  if [ -n "$CTX" ] && chcon "$CTX" "$EMPTY" 2>/dev/null; then
    ui_print "- labelled the replacement fragment ($CTX)"
  else
    ui_print "- (could not pre-label; the companion copies the context at runtime)"
  fi
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644 2>/dev/null
[ -f "$MODPATH/zygisk/arm64-v8a.so" ] && ui_print "- native payload present (arm64)" || ui_print "! native payload missing"

ui_print "- Requires ZygiskNext (or Zygisk) ON."
ui_print "- Reboot, then run the detector's StrongBox test. VINTF should read false."
