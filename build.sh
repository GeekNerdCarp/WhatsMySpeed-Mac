#!/bin/bash
# Builds build/WhatsMySpeed.app for Apple silicon and Intel Macs.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/WhatsMySpeed"

APP=build/WhatsMySpeed.app
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
strip -Sx "$APP/Contents/MacOS/WhatsMySpeed" # drops build-machine paths
cp Info.plist "$APP/Contents/"
cp LICENSE "$APP/Contents/Resources/"
swift make-icon.swift assets/logo.svg build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf build/AppIcon.iconset

# Set SIGN_ID to a Developer ID for a release. Otherwise the app is signed for this Mac only.
if [[ -n "${SIGN_ID:-}" ]]; then
    codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
else
    codesign --force --options runtime --sign - "$APP"
fi
codesign --verify --strict "$APP"
echo "Built $PWD/$APP"
