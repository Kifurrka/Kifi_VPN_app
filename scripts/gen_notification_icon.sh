#!/usr/bin/env bash
# Generates Android notification icon PNGs from a single source image.
#
# Put your PNG here (white silhouette on transparent, 96×96 px recommended):
#   assets/images/notification_icon.png
#
# Then run:
#   ./scripts/gen_notification_icon.sh

set -eo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/assets/images/notification_icon.png"
RES="$ROOT/android/app/src/main/res"

if [[ ! -f "$SRC" ]]; then
  echo "ERROR: Source file not found:"
  echo "  $SRC"
  echo ""
  echo "Create a white-on-transparent PNG and run this script again."
  exit 1
fi

# dpi:size pairs (plain list — compatible with macOS bash 3.2)
SIZES="mdpi:24 hdpi:36 xhdpi:48 xxhdpi:72 xxxhdpi:96"

echo "Generating notification icons from:"
echo "  $SRC"
echo ""

for entry in $SIZES; do
  dpi="${entry%%:*}"
  size="${entry##*:}"
  out_dir="$RES/drawable-$dpi"
  out_file="$out_dir/ic_notification.png"
  mkdir -p "$out_dir"
  sips -z "$size" "$size" "$SRC" --out "$out_file" >/dev/null
  echo "  drawable-$dpi/ic_notification.png  (${size}×${size})"
done

echo ""
echo "Done. Rebuild the app to apply the new notification icon."
