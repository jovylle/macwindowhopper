#!/bin/sh
# Builds build/MacWindowHopper.app: a release binary, Info.plist, and an ad hoc code signature.
# Name, bundle identifier and URL scheme come from Sources/MacWindowHopper/AppInfo.swift.
#
# Signing: if the local identity "MacWindowHopper Local Signing" exists (scripts/setup-signing.sh creates it once),
# every build is signed with it, so the app keeps one code identity and macOS keeps the Accessibility approval across
# rebuilds, for beta and release builds alike (same bundle identifier, same certificate). Set MWH_SIGN_IDENTITY to use a
# different identity name, for example a Developer ID certificate. Without any identity the build is ad hoc signed,
# which gives it a new code identity on every build, so macOS may drop the Accessibility grant after a rebuild.
# Only .build/ (SwiftPM) and build/MacWindowHopper.app are written.
# MWH_SUPPORT_URL and MWH_SUPPORT_KEY (both or neither) set the "Report a problem" endpoint and key in Info.plist.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_INFO="$ROOT/Sources/MacWindowHopper/AppInfo.swift"
EXECUTABLE="MacWindowHopper"
ICON="$ROOT/Resources/AppIcon.icns"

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

# Version from the VERSION file (see docs/RELEASING.md). The build number is the commit count, or 1 without git.
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION" 2>/dev/null || true)"
if [ -z "$VERSION" ]; then
    echo "build-app: VERSION is missing or empty" >&2
    exit 1
fi
BUILD_NUMBER="$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null || true)"
case "$BUILD_NUMBER" in
    ''|*[!0-9]*|0) BUILD_NUMBER=1 ;;
esac

if [ ! -f "$ICON" ]; then
    echo "build-app: $ICON is missing (run scripts/make-icon.sh)" >&2
    exit 1
fi

# "Report a problem" endpoint. Both variables must be set, or neither key is written (the report window then offers
# Copy report and Open a GitHub issue only). The values go into Info.plist, so they are XML-escaped. Never print them.
xml_escape() {
    sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}
REPORT_PLIST=""
if [ -n "${MWH_SUPPORT_URL:-}" ] && [ -n "${MWH_SUPPORT_KEY:-}" ]; then
    SUPPORT_URL_XML="$(printf '%s' "$MWH_SUPPORT_URL" | xml_escape)"
    SUPPORT_KEY_XML="$(printf '%s' "$MWH_SUPPORT_KEY" | xml_escape)"
    REPORT_PLIST="    <key>MWHSupportURL</key>
    <string>$SUPPORT_URL_XML</string>
    <key>MWHSupportKey</key>
    <string>$SUPPORT_KEY_XML</string>"
fi

cd "$ROOT"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/$EXECUTABLE"

APP="$ROOT/build/$DISPLAY_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/$EXECUTABLE"
mkdir -p "$APP/Contents/Resources"
cp "$ICON" "$APP/Contents/Resources/AppIcon.icns"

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
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD_NUMBER</string>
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
$REPORT_PLIST
</dict>
</plist>
PLIST

SIGN_IDENTITY="${MWH_SIGN_IDENTITY:-MacWindowHopper Local Signing}"
if security find-identity -p codesigning 2>/dev/null | grep -q "\"$SIGN_IDENTITY\""; then
    codesign --force --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" "$APP"
    echo "build-app: signed with \"$SIGN_IDENTITY\" (stable identity, the Accessibility approval is kept across builds)"
else
    codesign --force --sign - --identifier "$BUNDLE_ID" "$APP"
    echo "build-app: ad hoc signed. Run scripts/setup-signing.sh once so rebuilds keep the Accessibility approval." >&2
fi
echo "build-app: built $APP ($BUNDLE_ID)"
