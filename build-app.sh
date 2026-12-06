#!/bin/zsh
# Builds KeyboardOverlay.app (menu bar app, no Dock icon) next to this script.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP="KeyboardOverlay.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/KeyboardOverlay "$APP/Contents/MacOS/KeyboardOverlay"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>KeyboardOverlay</string>
    <key>CFBundleIdentifier</key><string>local.keyboard-overlay</string>
    <key>CFBundleExecutable</key><string>KeyboardOverlay</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP" >/dev/null
echo "Fertig: $(pwd)/$APP"
