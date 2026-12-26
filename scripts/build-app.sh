#!/usr/bin/env bash
# Builds dist/Mini Remote.app (Apple silicon, ad-hoc signed). Run on macOS.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(tr -d '[:space:]' < VERSION)"
swift build -c release --product MiniRemote
BIN="$(swift build -c release --show-bin-path)"
APP="dist/Mini Remote.app"
rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources"
cp "$BIN/MiniRemote" "$APP/Contents/MacOS/MiniRemote"
cp "$BIN"/*.dylib "$APP/Contents/Frameworks/"

ICONS="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONS"
for size in 16 32 128 256 512; do
  sips -z $size $size assets/icon.png --out "$ICONS/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) assets/icon.png --out "$ICONS/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONS" -o "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE THIRD-PARTY.md "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>MiniRemote</string>
  <key>CFBundleIdentifier</key><string>com.davidjohnsonmp.mini-remote</string>
  <key>CFBundleName</key><string>Mini Remote</string>
  <key>CFBundleDisplayName</key><string>Mini Remote</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>${GITHUB_RUN_NUMBER:-1}</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSLocalNetworkUsageDescription</key><string>Mini Remote connects to your Mac mini through Tailscale.</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"/Contents/Frameworks/*.dylib
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
ditto -c -k --keepParent "$APP" "dist/Mini-Remote-$VERSION.zip"
echo "Built $APP"
