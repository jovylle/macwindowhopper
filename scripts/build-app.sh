#!/bin/sh
# Builds build/MacWindowHopper.app: a release binary, Info.plist, and an ad hoc code signature.
# Name, bundle identifier and URL scheme come from Sources/MacWindowHopper/AppInfo.swift.
#
# Ad hoc signing (codesign --sign -) gives the app a new code identity on every build, so macOS may drop
# the Accessibility grant after a rebuild. Remove the app from the list and add it again when that happens.
# Only .build/ (SwiftPM) and build/MacWindowHopper.app are written.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_INFO="$ROOT/Sources/MacWindowHopper/AppInfo.swift"
EXECUTABLE="MacWindowHopper"
VERSION="0.1.0"

read_value() {
    sed -n "s/.*static let $1 = \"\(.*\)\".*/\1/p" "$APP_INFO"
}
DISPLAY_NAME="$(read_value displayName)"
BUNDLE_ID="$(read_value bundleIdentifier)"
URL_SCHEME="$(read_value urlScheme)"
if [ -z "$DISPLAY_NAME" ] || [ -z "$BUNDLE_ID" ] || [ -z "$URL_SCHEME" ]; then
    echo "build-app: could not read displayName, bundleIdentifier and urlScheme from AppInfo.swift" >&2
    exit 1
fi

cd "$ROOT"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/$EXECUTABLE"

APP="$ROOT/build/$DISPLAY_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/$EXECUTABLE"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>$DISPLAY_NAME</string>
    <key>CFBundleName</key>
    <string>$DISPLAY_NAME</string>
    <key>CFBundleExecutable</key>
    <string>$EXECUTABLE</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>$BUNDLE_ID</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>$URL_SCHEME</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
PLIST

codesign --force --sign - --identifier "$BUNDLE_ID" "$APP"
echo "build-app: built $APP ($BUNDLE_ID)"
