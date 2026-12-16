#!/bin/sh
# Local build: ./build.sh  ->  OhMyKeymint-webui-addon-<version>.zip (same layout CI builds)
set -e
cd "$(dirname "$0")"
# every test, as in the CI workflow (build.yml)
for t in tests/*.test.js; do node "$t"; done
for t in tests/*.test.sh; do sh "$t"; done
sh .github/scripts/build_dl.sh || echo "note: no Android build-tools here, the zip is built without bin/dl.jar (downloads then fall back to curl / busybox wget)"
ver=$(sed -n 's/^version=//p' module/module.prop)
out="OhMyKeymint-webui-addon-${ver}.zip"
rm -f "$out"
chmod 755 module/customize.sh module/uninstall.sh module/META-INF/com/google/android/update-binary
# Action button (health check): in the zip only while .github/action-button says "on"
rm -f module/action.sh
trap 'rm -f module/action.sh' EXIT
[ "$(head -n 1 .github/action-button 2>/dev/null)" = on ] && cp extras/action.sh module/action.sh
(cd module && zip -r9 "../$out" . -x '*.DS_Store')
echo "Built $out"
