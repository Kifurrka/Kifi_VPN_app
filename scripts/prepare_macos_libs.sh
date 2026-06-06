#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BIN_DIR="$ROOT_DIR/native/macos/bin"
VERSION="${HIDDIFY_CORE_VERSION:-v4.1.0}"
URL="https://github.com/hiddify/hiddify-core/releases/download/${VERSION}/hiddify-lib-macos.tar.gz"

mkdir -p "$BIN_DIR"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Downloading Hiddify core ${VERSION} for macOS..."
curl -fsSL "$URL" -o "$TMP_DIR/hiddify-lib-macos.tar.gz"
tar -xzf "$TMP_DIR/hiddify-lib-macos.tar.gz" -C "$TMP_DIR"

while IFS= read -r -d '' file; do
  base="$(basename "$file")"
  case "$base" in
    hiddify-core.dylib|libcore.dylib|libcronet.dylib)
      cp "$file" "$BIN_DIR/$base"
      echo "Installed $base"
      ;;
  esac
done < <(find "$TMP_DIR" -type f -print0)

if [[ ! -f "$BIN_DIR/hiddify-core.dylib" && -f "$BIN_DIR/libcore.dylib" ]]; then
  cp "$BIN_DIR/libcore.dylib" "$BIN_DIR/hiddify-core.dylib"
  echo "Created hiddify-core.dylib alias from libcore.dylib"
fi

if [[ ! -f "$BIN_DIR/hiddify-core.dylib" ]]; then
  echo "ERROR: hiddify-core.dylib not found after extraction" >&2
  exit 1
fi

echo "macOS native libs ready in $BIN_DIR"
