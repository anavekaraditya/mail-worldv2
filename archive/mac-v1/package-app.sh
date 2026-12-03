#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"  # Archived: builds the pre-revamp app. Restore Sources/ into a package target to run it.
cd "$ROOT"

swift build -c release
PRODUCT="$(swift build -c release --show-bin-path)"
APP="$ROOT/Mailroom.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$PRODUCT/MailroomMac" "$APP/Contents/MacOS/MailroomMac"
cp -R "$PRODUCT/MailroomMac_MailroomMac.bundle" "$APP/Contents/Resources/"

# Build a Finder/Dock icon from the supplied square envelope artwork.
ICONSET="$ROOT/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
for spec in "16:icon_16x16" "32:icon_16x16@2x" "32:icon_32x32" "64:icon_32x32@2x" "128:icon_128x128" "256:icon_128x128@2x" "256:icon_256x256" "512:icon_256x256@2x" "512:icon_512x512" "1024:icon_512x512@2x"; do
  size="${spec%%:*}"
  name="${spec#*:}"
  sips -z "$size" "$size" "$ROOT/AppIcon.png" --out "$ICONSET/$name.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Mailroom.icns"
rm -rf "$ICONSET"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MailroomMac</string>
<key>CFBundleIdentifier</key><string>com.mailroom.desktop</string>
<key>CFBundleName</key><string>Mailroom</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Mailroom.icns</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
</dict></plist>
PLIST

echo "Packaged $APP"
