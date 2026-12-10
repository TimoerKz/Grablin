#!/bin/bash
# Builds Grablin.app with only the Command Line Tools. Needs macOS 14 or newer.
set -euo pipefail
cd "$(dirname "$0")"
APP=Grablin.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Grablin.icns LICENSE "$APP/Contents/Resources/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.0" main.swift editor.swift history.swift ocr.swift markup.swift -o "$APP/Contents/MacOS/Grablin"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Grablin</string>
  <key>CFBundleIdentifier</key><string>local.grablin.app</string>
  <key>CFBundleName</key><string>Grablin</string>
  <key>CFBundleIconFile</key><string>Grablin</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>2.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
# Set SIGN_ID to your self-signed certificate name to keep the screen permission across builds.
if [ -z "${SIGN_ID:-}" ] && security find-identity -v -p codesigning | grep -q '"Snap Dev"'; then
  SIGN_ID="Snap Dev"
fi
codesign --force --sign "${SIGN_ID:--}" "$APP"
echo "Done: $PWD/$APP"
