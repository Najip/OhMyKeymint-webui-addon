#!/bin/sh
# Builds module/bin/dl.jar, the tiny HTTPS downloader the module's scripts use (source: tools/dl, our own code).
# Needs a JDK (javac) and Android build-tools (d8, it turns Java classes into Android's dex format).
set -e
cd "$(dirname "$0")/../.."
D8="${D8:-}"
if [ -z "$D8" ]; then
  for d in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" /usr/local/lib/android/sdk; do
    [ -n "$d" ] && [ -d "$d/build-tools" ] || continue
    D8=$(ls "$d"/build-tools/*/d8 2>/dev/null | sort -V | tail -n 1)
    [ -n "$D8" ] && break
  done
fi
[ -n "$D8" ] && [ -x "$D8" ] || { echo "d8 not found (Android build-tools): module/bin/dl.jar not built" >&2; exit 3; }
T=$(mktemp -d)
javac --release 8 -nowarn -d "$T/classes" tools/dl/najip/dl/Main.java
"$D8" --release --min-api 21 --output "$T/dl.jar" "$T/classes/najip/dl/Main.class"
mkdir -p module/bin
cp "$T/dl.jar" module/bin/dl.jar
rm -rf "$T"
ls -l module/bin/dl.jar
