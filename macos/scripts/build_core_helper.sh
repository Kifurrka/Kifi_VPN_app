#!/bin/bash
set -euo pipefail

SRC="${SRCROOT}/HiddifyCoreHelper/main.swift"
OUT="${BUILT_PRODUCTS_DIR}/${PRODUCT_NAME}.app/Contents/Resources/HiddifyCoreHelper"

mkdir -p "$(dirname "${OUT}")"
xcrun swiftc "${SRC}" -o "${OUT}" -framework Foundation
chmod +x "${OUT}"
