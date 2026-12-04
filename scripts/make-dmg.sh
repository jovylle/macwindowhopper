#!/bin/sh
# Packs build/MacWindowHopper.app into build/MacWindowHopper-<version>.dmg: a compressed (UDZO) disk image with an
# Applications link, plus build/MacWindowHopper-<version>.dmg.sha256 (shasum -a 256). Run scripts/build-app.sh first.
# Uses only hdiutil, ditto and shasum from macOS. No network. The DMG is not signed or notarized (docs/RELEASING.md).
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/MacWindowHopper.app"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION" 2>/dev/null || true)"

if [ -z "$VERSION" ]; then
    echo "make-dmg: VERSION is missing or empty" >&2
    exit 1
fi
if [ ! -d "$APP" ]; then
    echo "make-dmg: $APP not found. Run scripts/build-app.sh first." >&2
    exit 1
fi

NAME="MacWindowHopper-$VERSION"
DMG="$ROOT/build/$NAME.dmg"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/mwh-dmg.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT

# ditto keeps the code signature and extended attributes that a plain cp can drop.
ditto "$APP" "$STAGE/MacWindowHopper.app"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG" "$DMG.sha256"
hdiutil create -volname "MacWindowHopper $VERSION" -srcfolder "$STAGE" -format UDZO "$DMG"

(cd "$ROOT/build" && shasum -a 256 "$NAME.dmg" > "$NAME.dmg.sha256")
echo "make-dmg: wrote $DMG"
cat "$DMG.sha256"
