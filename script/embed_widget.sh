#!/usr/bin/env bash
set -euo pipefail
app="$1"
arch="$2"
version="$3"
root="$(cd "$(dirname "$0")/.." && pwd)"
contents="$app/Contents/PlugIns/LoeBalanceWidget.appex/Contents"
mkdir -p "$contents/MacOS"
plutil -convert xml1 -o "$contents/Info.plist" - <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>cx.loe.LoeBalance.Widget</string>
<key>CFBundleExecutable</key><string>LoeBalanceWidget</string>
<key>CFBundleName</key><string>LoeBalance</string>
<key>CFBundleDisplayName</key><string>LoeBalance</string>
<key>CFBundlePackageType</key><string>XPC!</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>NSExtension</key><dict>
<key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string>
</dict></dict></plist>
PLIST
xcrun swiftc -O -target "$arch-apple-macosx14.0" -application-extension \
    -Xlinker -e -Xlinker _NSExtensionMain "$root/Sources/LoeBalance/Core/WidgetSnapshot.swift" \
    "$root/Widget/LoeBalanceWidget.swift" -o "$contents/MacOS/LoeBalanceWidget"
codesign --force --sign - --entitlements "$root/Widget/Widget.entitlements" "$contents/.."
