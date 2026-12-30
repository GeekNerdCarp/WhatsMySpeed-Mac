#!/bin/bash
# Builds a signed, notarized release in dist/:
#   WhatsMySpeed.dmg  for new installs
#   WhatsMySpeed.zip  what Sparkle downloads to update an installed copy
#   appcast.xml       the update list, signed with the Sparkle key in the maintainer's Keychain
# Release notes come from this version's section of CHANGELOG.md. Publish all three on one release tagged vX.Y.Z.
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
ditto -c -k --keepParent "$APP" dist/WhatsMySpeed.zip

ditto "$APP" dist/stage/WhatsMySpeed.app
ln -s /Applications dist/stage/Applications
hdiutil create -quiet -volname WhatsMySpeed -srcfolder dist/stage -format UDZO "$DMG"
rm -rf dist/stage dist/app.zip
codesign --force --timestamp --sign "$SIGN_ID" "$DMG"
xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$DMG"

spctl --assess --type execute -v "$APP"
spctl --assess --type open --context context:primary-signature -v "$DMG"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
mkdir dist/feed
cp dist/WhatsMySpeed.zip dist/feed/
awk -v v="## $VERSION" '$0 == v {on=1; next} /^## / {on=0} on' CHANGELOG.md > dist/feed/WhatsMySpeed.md
.build/artifacts/sparkle/Sparkle/bin/generate_appcast --embed-release-notes \
    --download-url-prefix "https://github.com/GeekNerdCarp/WhatsMySpeed-Mac/releases/download/v$VERSION/" dist/feed
mv dist/feed/appcast.xml dist/
rm -rf dist/feed
ls -1 dist
