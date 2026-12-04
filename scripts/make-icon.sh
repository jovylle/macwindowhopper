#!/bin/sh
# Rebuilds Resources/AppIcon.icns offline. The 1024 x 1024 PNG comes from the hidden flag
# `MacWindowHopper --render-icon` (Sources/MacWindowHopper/IconRender.swift). sips makes the sizes and
# iconutil writes the .icns. Only sips and iconutil (both part of macOS) and swift are used. No network.
#
# Writes Resources/AppIcon.icns. The 1024 px PNG and the .iconset folder stay in a new temporary folder,
# whose path is printed, so the drawing can be checked by eye.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/MacWindowHopper"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/mwh-icon.XXXXXX")"
SET="$WORK/AppIcon.iconset"
mkdir -p "$SET"
PNG="$WORK/AppIcon-1024.png"

"$BIN" --render-icon "$PNG"

for SIZE in 16 32 128 256 512; do
    DOUBLE=$((SIZE * 2))
    sips -z "$SIZE" "$SIZE" "$PNG" --out "$SET/icon_${SIZE}x${SIZE}.png" >/dev/null
    sips -z "$DOUBLE" "$DOUBLE" "$PNG" --out "$SET/icon_${SIZE}x${SIZE}@2x.png" >/dev/null
done

mkdir -p "$ROOT/Resources"
iconutil -c icns "$SET" -o "$ROOT/Resources/AppIcon.icns"
echo "make-icon: wrote $ROOT/Resources/AppIcon.icns"
echo "make-icon: 1024 px PNG kept at $PNG"
