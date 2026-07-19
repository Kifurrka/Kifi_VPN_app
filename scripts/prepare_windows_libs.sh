#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BIN_DIR="$ROOT_DIR/native/windows/bin"
VERSION="${HIDDIFY_CORE_VERSION:-v4.1.0}"
URL="https://github.com/hiddify/hiddify-core/releases/download/${VERSION}/hiddify-lib-windows-amd64.tar.gz"

mkdir -p "$BIN_DIR"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Downloading Hiddify core ${VERSION}..."
curl -fsSL "$URL" -o "$TMP_DIR/hiddify-lib-windows-amd64.tar.gz"
tar -xzf "$TMP_DIR/hiddify-lib-windows-amd64.tar.gz" -C "$TMP_DIR"

copy_if_exists() {
  if [[ -f "$1" ]]; then
    cp "$1" "$BIN_DIR/$(basename "$1")"
    echo "Installed $(basename "$1")"
  fi
}

while IFS= read -r -d '' file; do
  base="$(basename "$file")"
  case "$base" in
    hiddify-core.dll|libcore.dll|wintun.dll|libcronet.dll|HiddifyCli.exe)
      cp "$file" "$BIN_DIR/$base"
      echo "Installed $base"
      ;;
  esac
done < <(find "$TMP_DIR" -type f -print0)

if [[ ! -f "$BIN_DIR/hiddify-core.dll" && -f "$BIN_DIR/libcore.dll" ]]; then
  cp "$BIN_DIR/libcore.dll" "$BIN_DIR/hiddify-core.dll"
  echo "Created hiddify-core.dll alias from libcore.dll"
fi

if [[ ! -f "$BIN_DIR/hiddify-core.dll" ]]; then
  echo "ERROR: hiddify-core.dll not found after extraction" >&2
  exit 1
fi

# wintun.dll is required at runtime for the Windows TUN adapter but is NOT
# shipped in the hiddify-core release tarball, so fetch it from wintun.net.
if [[ ! -f "$BIN_DIR/wintun.dll" ]]; then
  WINTUN_VERSION="${WINTUN_VERSION:-0.14.1}"
  echo "Downloading wintun ${WINTUN_VERSION}..."
  curl -fsSL "https://www.wintun.net/builds/wintun-${WINTUN_VERSION}.zip" \
    -o "$TMP_DIR/wintun.zip"
  unzip -o "$TMP_DIR/wintun.zip" -d "$TMP_DIR/wintun-extract" >/dev/null
  cp "$TMP_DIR/wintun-extract/wintun/bin/amd64/wintun.dll" "$BIN_DIR/wintun.dll"
  echo "Installed wintun.dll (amd64)"
fi

echo "Windows native libs ready in $BIN_DIR"
