#!/usr/bin/env bash
# Build the arm64 Zygisk .so for the per-app StrongBox VINTF hide.
# Needs the Android NDK: set ANDROID_NDK_HOME, or keep the default below.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
NDK=${ANDROID_NDK_HOME:-/home/claude/ndk/android-ndk-r27c}
TC="$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
API=29
OUT="$HERE/module/zygisk"
mkdir -p "$OUT"
"$TC/aarch64-linux-android$API-clang++" \
  -std=c++17 -O2 -fPIC -shared \
  -I"$HERE/jni" \
  "$HERE/jni/sbhide_vintf.cpp" \
  -o "$OUT/arm64-v8a.so" \
  -llog -static-libstdc++ -Wl,--gc-sections -s
echo "built: $OUT/arm64-v8a.so"
"$TC/llvm-readelf" -h "$OUT/arm64-v8a.so" 2>/dev/null | grep -E 'Machine|Type' || true
