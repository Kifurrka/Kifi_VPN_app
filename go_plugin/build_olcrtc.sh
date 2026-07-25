#!/usr/bin/env bash
# Builds the olcRTC c-shared library for the platforms this project ships.
#
#   ./build_olcrtc.sh android   -> android/app/src/main/jniLibs/<abi>/libolcrtc.so
#   ./build_olcrtc.sh macos     -> native/macos/bin/libolcrtc.dylib
#   ./build_olcrtc.sh windows   -> native/windows/bin/libolcrtc.dll   (needs mingw)
#   ./build_olcrtc.sh all       -> everything available on this host
#
# The engine lives in go_plugin/olcrtc (vendored). We build ./cmd/olcrtc-cgo,
# which exports the full lifecycle (see cmd/olcrtc-cgo/lifecycle.go).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
ENGINE="$ROOT/olcrtc"
PROJECT="$(cd "$ROOT/.." && pwd)"
# API 26 matches the app's minSdk and provides getifaddrs (API 24+), which
# internal/protect/pionnet_android.go needs for Android interface enumeration.
API=26
PKG="./cmd/olcrtc-cgo"

LDFLAGS="-s -w"

build_android() {
  local ndk="${ANDROID_NDK_HOME:-}"
  if [[ -z "$ndk" || ! -d "$ndk/toolchains/llvm/prebuilt" ]]; then
    if [[ -d "$HOME/Library/Android/sdk/ndk" ]]; then
      ndk="$(ls -d "$HOME/Library/Android/sdk/ndk/"* 2>/dev/null | sort -V | tail -1)"
    elif [[ -d "$HOME/Android/Sdk/ndk" ]]; then
      ndk="$(ls -d "$HOME/Android/Sdk/ndk/"* 2>/dev/null | sort -V | tail -1)"
    fi
  fi
  [[ -n "$ndk" ]] || { echo "ANDROID_NDK_HOME is not set" >&2; exit 1; }

  local tc="$ndk/toolchains/llvm/prebuilt"
  if [[ -d "$tc/darwin-x86_64" ]]; then tc="$tc/darwin-x86_64/bin"
  elif [[ -d "$tc/linux-x86_64" ]]; then tc="$tc/linux-x86_64/bin"
  else echo "Unsupported NDK toolchain layout under $ndk" >&2; exit 1; fi

  local out="$PROJECT/android/app/src/main/jniLibs"
  local jni_src="$PROJECT/android/app/src/main/cpp/olcrtc_jni.cpp"
  _android_abi arm64 arm64-v8a   "$tc/aarch64-linux-android${API}-clang" "$out" "$tc" "$jni_src"
  _android_abi arm   armeabi-v7a "$tc/armv7a-linux-androideabi${API}-clang" "$out" "$tc" "$jni_src"
  _android_abi amd64 x86_64      "$tc/x86_64-linux-android${API}-clang" "$out" "$tc" "$jni_src"
  echo "Android: built libolcrtc.so for arm64-v8a, armeabi-v7a, x86_64."
}

_android_abi() {
  local goarch=$1 abi=$2 cc=$3 out=$4 tc=$5 jni_src=$6
  local cxx="${cc/-clang/-clang++}"
  local build_dir="$ENGINE/cmd/olcrtc-cgo/.build"
  mkdir -p "$out/$abi" "$build_dir"

  echo "Compiling JNI bridge for $abi"
  "$cxx" -std=c++17 -fPIC -O2 -DANDROID -c "$jni_src" -o "$build_dir/olcrtc_jni.o"
  rm -f "$build_dir/libolcrtc_jni.a"
  "$tc/llvm-ar" rcs "$build_dir/libolcrtc_jni.a" "$build_dir/olcrtc_jni.o"

  echo "Building libolcrtc.so for $abi (Go + JNI)"
  ( cd "$ENGINE" && CGO_ENABLED=1 GOOS=android GOARCH="$goarch" CC="$cc" CXX="$cxx" \
      CGO_LDFLAGS_ALLOW='-Wl,.*' \
      go build -buildmode=c-shared -ldflags "$LDFLAGS -checklinkname=0" -trimpath \
      -o "$out/$abi/libolcrtc.so" "$PKG" )
  rm -f "$out/$abi/libolcrtc.h"
}

build_macos() {
  local out="$PROJECT/native/macos/bin"
  mkdir -p "$out"
  echo "Building libolcrtc.dylib (macos)"
  ( cd "$ENGINE" && CGO_ENABLED=1 go build -buildmode=c-shared \
      -ldflags "$LDFLAGS" -trimpath -o "$out/libolcrtc.dylib" "$PKG" )
  rm -f "$out/libolcrtc.h"
  echo "macos: built native/macos/bin/libolcrtc.dylib"
}

build_windows() {
  local out="$PROJECT/native/windows/bin"
  mkdir -p "$out"
  echo "Building libolcrtc.dll (windows/amd64)"
  ( cd "$ENGINE" && CGO_ENABLED=1 GOOS=windows GOARCH=amd64 \
      CC="${WIN_CC:-x86_64-w64-mingw32-gcc}" \
      go build -buildmode=c-shared -ldflags "$LDFLAGS" -trimpath \
      -o "$out/libolcrtc.dll" "$PKG" )
  rm -f "$out/libolcrtc.h"
  echo "windows: built native/windows/bin/libolcrtc.dll"
}

target="${1:-all}"
case "$target" in
  android) build_android ;;
  macos)   build_macos ;;
  windows) build_windows ;;
  all)
    build_macos
    [[ "$(uname -s)" == "Darwin" ]] && command -v x86_64-w64-mingw32-gcc >/dev/null 2>&1 && build_windows || true
    ( build_android ) || echo "Android skipped (no NDK)."
    ;;
  *) echo "usage: $0 {android|macos|windows|all}" >&2; exit 2 ;;
esac
