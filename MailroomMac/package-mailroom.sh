#!/bin/zsh
# Builds dist/Mailroom.app, separate from the legacy Mailroom.app bundle.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release --product Mailroom
APP="dist/Mailroom.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Mailroom" "$APP/Contents/MacOS/Mailroom"
# The icon artwork. Change this line to use another image; delete the file to fall back to the drawn mark.
ART="AppIcon-v3.png"
ICONS="$(mktemp -d)/Mailroom.iconset"
if [[ -f "$ART" ]]; then FROM=(--from "$ART"); echo "Icon from $ART"; else FROM=(); echo "Icon drawn in code"; fi
"$APP/Contents/MacOS/Mailroom" --iconset "$ICONS" "${FROM[@]}" && iconutil -c icns "$ICONS" -o "$APP/Contents/Resources/Mailroom.icns"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Mailroom</string>
<key>CFBundleIdentifier</key><string>com.mailroom.office</string>
<key>CFBundleName</key><string>Mailroom</string>
<key>CFBundleIconFile</key><string>Mailroom</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>BUILD_NUMBER</string>
<key>CFBundleShortVersionString</key><string>VERSION_NUMBER</string>
<key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
# release.sh passes VERSION and BUILD. Local builds keep the defaults.
sed -i '' -e "s/VERSION_NUMBER/${VERSION:-0.2.0}/" -e "s/BUILD_NUMBER/${BUILD:-1}/" "$APP/Contents/Info.plist"
# Your Google client, if present, is built in so people only click "Sign in with Google". It is git-ignored.
if [[ -f google-client.json ]]; then cp google-client.json "$APP/Contents/Resources/google-client.json"; echo "Built in Google client"
else echo "No google-client.json: people will be asked to choose a client file"; fi
# A stable identity lets Keychain recognise the app after every rebuild. release.sh re-signs for distribution.
ID="$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')"
codesign --force --sign "${ID:--}" "$APP" || { echo "Signing failed, using an ad hoc signature"; codesign --force --sign - "$APP"; }
echo "Packaged $PWD/$APP"
