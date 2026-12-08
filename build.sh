#!/bin/sh
# Local build: ./build.sh  ->  OhMyKeymint-webui-addon-<version>.zip (same layout CI builds)
set -e
cd "$(dirname "$0")"
node tests/toml.test.js && node tests/i18n.test.js && node tests/data.test.js && node tests/version.test.js && node tests/submit.test.js && node tests/autotarget.test.js && sh tests/omk_check.test.sh && sh tests/pif_check.test.sh && sh tests/customize_pif.test.sh && sh tests/link.test.sh && sh tests/selfupdate.test.sh && sh tests/debuglog.test.sh && sh tests/tee_setup.test.sh && sh tests/customize_tee.test.sh && sh tests/customize_link.test.sh && sh tests/customize_hot.test.sh && sh tests/action.test.sh && sh tests/uninstall.test.sh && sh tests/status.test.sh && sh tests/crosswebui.test.sh && sh tests/health_fix.test.sh && sh tests/strongbox.test.sh && node tests/sha256.test.js
sh .github/scripts/build_dl.sh || echo "note: no Android build-tools here, the zip is built without bin/dl.jar (downloads then fall back to curl / busybox wget)"
ver=$(sed -n 's/^version=//p' module/module.prop)
out="OhMyKeymint-webui-addon-${ver}.zip"
rm -f "$out"
chmod 755 module/customize.sh module/uninstall.sh module/META-INF/com/google/android/update-binary
# Action button (health check): in the zip only while .github/action-button says "on"
[ "$(head -n 1 .github/action-button 2>/dev/null)" = on ] && cp extras/action.sh module/action.sh
(cd module && zip -r9 "../$out" . -x '*.DS_Store')
rm -f module/action.sh
echo "Built $out"
