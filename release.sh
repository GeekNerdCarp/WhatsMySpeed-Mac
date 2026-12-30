#!/bin/bash
# Builds the signed, notarized dist/WhatsMySpeed.dmg.
#   SIGN_ID         "Developer ID Application: Name (TEAMID)"
#   NOTARY_PROFILE  keychain profile made with: xcrun notarytool store-credentials
set -euo pipefail
cd "$(dirname "$0")"
: "${SIGN_ID:?Set SIGN_ID to your Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to your notarytool keychain profile}"
export SIGN_ID

./build.sh
APP=build/WhatsMySpeed.app
DMG=dist/WhatsMySpeed.dmg
rm -rf dist
mkdir -p dist/stage

# Staple the app too, so the installed copy opens without a network connection.
ditto -c -k --keepParent "$APP" dist/app.zip
xcrun notarytool submit dist/app.zip --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"

ditto "$APP" dist/stage/WhatsMySpeed.app
ln -s /Applications dist/stage/Applications
hdiutil create -quiet -volname WhatsMySpeed -srcfolder dist/stage -format UDZO "$DMG"
rm -rf dist/stage dist/app.zip
codesign --force --timestamp --sign "$SIGN_ID" "$DMG"
xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$DMG"

spctl --assess --type execute -v "$APP"
spctl --assess --type open --context context:primary-signature -v "$DMG"
