#!/bin/bash
# Builds build/WhatsMySpeed.app for Apple silicon and Intel Macs.
#
# For testing the updater only: WMS_VERSION, WMS_BUILD, WMS_BUNDLE_ID, and WMS_FEED_URL (allows local HTTP).
# CFBundleVersion in Info.plist must go up with every release, because Sparkle compares it.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/WhatsMySpeed"

APP=build/WhatsMySpeed.app
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/"
strip -Sx "$APP/Contents/MacOS/WhatsMySpeed" # drops build-machine paths
cp Info.plist "$APP/Contents/"
plist() { /usr/libexec/PlistBuddy -c "$1" "$APP/Contents/Info.plist"; }
if [[ -n "${WMS_VERSION:-}" ]]; then plist "Set CFBundleShortVersionString $WMS_VERSION"; fi
if [[ -n "${WMS_BUILD:-}" ]]; then plist "Set CFBundleVersion $WMS_BUILD"; fi
if [[ -n "${WMS_BUNDLE_ID:-}" ]]; then plist "Set CFBundleIdentifier $WMS_BUNDLE_ID"; fi
if [[ -n "${WMS_FEED_URL:-}" ]]; then
    plist "Set SUFeedURL $WMS_FEED_URL"
    plist "Add NSAppTransportSecurity:NSAllowsLocalNetworking bool true"
fi

# The app isn't sandboxed, so Sparkle's XPC services aren't needed.
FW="$APP/Contents/Frameworks/Sparkle.framework"
ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$FW"
for extra in XPCServices Headers PrivateHeaders Modules; do rm -rf "$FW/$extra" "$FW/Versions/B/$extra"; done
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/WhatsMySpeed"
cp LICENSE "$APP/Contents/Resources/"
mkdir "$APP/Contents/Resources/Themes"
cp Themes/*.html Themes/panels.js Themes/FONT-LICENSES.txt "$APP/Contents/Resources/Themes/"
swift make-icon.swift assets/logo.svg build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf build/AppIcon.iconset

# Set SIGN_ID to a Developer ID for a release. Otherwise the app is signed for this Mac only.
sign() {
    if [[ -n "${SIGN_ID:-}" ]]; then
        codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$1"
    else
        # No hardened runtime: it would refuse to load Sparkle without a shared team ID.
        codesign --force --sign - "$1"
    fi
}
# From the inside out: Sparkle's helpers, the framework, then the app.
sign "$FW/Versions/B/Autoupdate"
sign "$FW/Versions/B/Updater.app"
sign "$FW"
sign "$APP"
codesign --verify --deep --strict "$APP"
echo "Built $PWD/$APP"
