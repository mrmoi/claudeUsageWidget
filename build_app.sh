#!/bin/zsh
# Builds UsageWidget.app from UsageWidget.swift and icon/UsageWidget.icns
set -e
cd "$(dirname "$0")"
APP=UsageWidget.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O UsageWidget.swift -o "$APP/Contents/MacOS/UsageWidget"
cp icon/UsageWidget.icns "$APP/Contents/Resources/UsageWidget.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>UsageWidget</string>
  <key>CFBundleDisplayName</key><string>Usage Widget</string>
  <key>CFBundleIdentifier</key><string>com.local.UsageWidget</string>
  <key>CFBundleExecutable</key><string>UsageWidget</string>
  <key>CFBundleIconFile</key><string>UsageWidget</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
