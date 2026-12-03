#!/bin/zsh
# Builds a Mailroom.dmg that opens on other people's Macs without a security warning.
#
# Needs, once (see RELEASE.md):
#   - a "Developer ID Application" certificate in your keychain (paid Apple Developer Program)
#   - a notary profile saved with:
#       xcrun notarytool store-credentials mailroom-notary --apple-id <you> --team-id <TEAM>
#
# Usage: VERSION=0.3.0 BUILD=3 ./release.sh
set -euo pipefail
cd "$(dirname "$0")"
: "${VERSION:?Set VERSION, for example VERSION=0.3.0}"
: "${BUILD:?Set BUILD, a number that goes up with every release}"
PROFILE="${NOTARY_PROFILE:-mailroom-notary}"

ID="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')"
if [[ -z "$ID" ]]; then
  echo "No Developer ID Application certificate found. Create one at developer.apple.com/account/resources/certificates, then try again."
  exit 1
fi
if ! xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  echo "No notary profile named $PROFILE. Run: xcrun notarytool store-credentials $PROFILE --apple-id <you> --team-id <TEAM>"
  exit 1
fi
if [[ ! -f google-client.json ]]; then
  echo "google-client.json is missing, so people could not sign in to Gmail. See GMAIL_SETUP.md."
  exit 1
fi

VERSION="$VERSION" BUILD="$BUILD" ./package-mailroom.sh
APP="dist/Mailroom.app"

echo "Signing with $ID"
# Hardened runtime and a secure timestamp are what notarization checks for.
codesign --force --options runtime --timestamp --sign "$ID" "$APP"
codesign --verify --strict --verbose=2 "$APP"

DMG="dist/Mailroom-$VERSION.dmg"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Mailroom" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
codesign --force --timestamp --sign "$ID" "$DMG"

echo "Sending to Apple for notarization. This usually takes a few minutes."
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature --verbose "$DMG"
echo "Ready: $PWD/$DMG"
