#!/bin/sh
# Builds a flashable zip: ./build.sh  ->  omk-control-<version>.zip
set -e
cd "$(dirname "$0")"
ver=$(sed -n 's/^version=//p' module.prop)
out="omk-control-${ver}.zip"
rm -f "$out"
zip -r9 "$out" module.prop customize.sh uninstall.sh webroot -x '*.DS_Store'
echo "Built $out"
