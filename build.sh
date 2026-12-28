#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=AlterEgo.app/Contents
mkdir -p "$app/MacOS"
mkdir -p "$app/Resources" "$TMPDIR/AlterEgo.iconset"
swift -module-cache-path "$TMPDIR/AlterEgoModules" Tools/Icon.swift "$TMPDIR/AlterEgo.iconset"
iconutil -c icns "$TMPDIR/AlterEgo.iconset" -o "$app/Resources/AlterEgo.icns"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.alterego.voice</string>
<key>CFBundleIconFile</key><string>AlterEgo.icns</string>
<key>CFBundleName</key><string>AlterEgo</string>
<key>CFBundleExecutable</key><string>AlterEgo</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.5.0</string>
<key>CFBundleVersion</key><string>5</string>
<key>NSMicrophoneUsageDescription</key><string>Transform your microphone locally for preview or calls.</string>
</dict></plist>
PLIST
swiftc -target arm64-apple-macos14.0 -module-cache-path "$TMPDIR/AlterEgoModules" -parse-as-library -O *.swift -o "$app/MacOS/AlterEgo"
codesign --force --sign - AlterEgo.app
