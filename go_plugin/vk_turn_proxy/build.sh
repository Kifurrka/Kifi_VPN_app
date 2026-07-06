#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/../../android/app/src/main/jniLibs"
API=21

if [[ -z "${ANDROID_NDK_HOME:-}" || ! -d "${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt" ]]; then
  if [[ -d "$HOME/Library/Android/sdk/ndk" ]]; then
    ANDROID_NDK_HOME="$(ls -d "$HOME/Library/Android/sdk/ndk/"* 2>/dev/null | sort -V | tail -1)"
  elif [[ -d "$HOME/Android/Sdk/ndk" ]]; then
    ANDROID_NDK_HOME="$(ls -d "$HOME/Android/Sdk/ndk/"* 2>/dev/null | sort -V | tail -1)"
  fi
fi

if [[ -z "${ANDROID_NDK_HOME:-}" ]]; then
  echo "ANDROID_NDK_HOME is not set" >&2
  exit 1
fi

TOOLCHAIN="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt"
if [[ -d "$TOOLCHAIN/darwin-x86_64" ]]; then
  TOOLCHAIN="$TOOLCHAIN/darwin-x86_64/bin"
elif [[ -d "$TOOLCHAIN/linux-x86_64" ]]; then
  TOOLCHAIN="$TOOLCHAIN/linux-x86_64/bin"
else
  echo "Unsupported NDK toolchain layout under $ANDROID_NDK_HOME" >&2
  exit 1
fi

build_abi() {
  local goarch=$1
  local abi=$2
  local cc
  local cxx

  case "$goarch" in
    arm64) cc="$TOOLCHAIN/aarch64-linux-android${API}-clang"; cxx="$TOOLCHAIN/aarch64-linux-android${API}-clang++" ;;
    arm) cc="$TOOLCHAIN/armv7a-linux-androideabi${API}-clang"; cxx="$TOOLCHAIN/armv7a-linux-androideabi${API}-clang++" ;;
    amd64) cc="$TOOLCHAIN/x86_64-linux-android${API}-clang"; cxx="$TOOLCHAIN/x86_64-linux-android${API}-clang++" ;;
    *) echo "unsupported GOARCH=$goarch" >&2; return 1 ;;
  esac

  local jni_src="$ROOT/../../android/app/src/main/cpp/vk_turn_proxy_jni.cpp"
  local jni_obj="$ROOT/.build/jni_bridge.o"
  local jni_lib="$ROOT/.build/libjni_bridge.a"
  mkdir -p "$ROOT/.build"
  echo "Compiling JNI bridge for $abi"
  "$cxx" -std=c++17 -fPIC -O2 -DANDROID -c "$jni_src" -o "$jni_obj"
  rm -f "$jni_lib"
  "$TOOLCHAIN/llvm-ar" rcs "$jni_lib" "$jni_obj"

  mkdir -p "$OUT/$abi"
  echo "Building libvkturnproxy.so for $abi (Go + JNI)"

  CGO_ENABLED=1 GOOS=android GOARCH="$goarch" CC="$cc" CXX="$cxx" \
    CGO_LDFLAGS_ALLOW='-Wl,-z,max-page-size=16384' \
    go build -buildmode=c-shared \
      -ldflags "-s -w -checklinkname=0" \
      -trimpath \
      -o "$OUT/$abi/libvkturnproxy.so" \
      ./mobile

  rm -f "$OUT/$abi/libvkturnproxy.h"
}

cd "$ROOT"
go mod tidy

build_abi arm64 arm64-v8a
build_abi arm armeabi-v7a
build_abi amd64 x86_64

echo "Done. Built libvkturnproxy.so for arm64-v8a, armeabi-v7a, and x86_64."
