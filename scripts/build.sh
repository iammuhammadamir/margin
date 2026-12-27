#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
app="${MARGIN_APP_PATH:-${RELAY_APP_PATH:-dist/Margin.app}}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/Margin.iconset
swift scripts/icon.swift .build/Margin.iconset
iconutil -c icns .build/Margin.iconset -o "$app/Contents/Resources/Margin.icns"
cp "$(swift build -c release --show-bin-path)/MacPad" "$app/Contents/MacOS/Margin"
resources="$app/Contents/Resources"
client="$HOME/Library/Application Support/Relay/GoogleClient.json"
if [[ -f "$client" ]]; then
    install -m 600 "$client" "$resources/GoogleClient.json"
fi
install -m 644 .build/checkouts/AppAuth-iOS/LICENSE "$resources/AppAuth-LICENSE.txt"
for bundle in "$(swift build -c release --show-bin-path)"/AppAuth_*.bundle; do
    ditto "$bundle" "$resources/$(basename "$bundle")"
done
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
<key>CFBundleDisplayName</key><string>Margin</string>
<key>CFBundleName</key><string>Margin</string>
<key>CFBundleExecutable</key><string>Margin</string>
<key>CFBundleIdentifier</key><string>local.focusnotepad.Relay</string>
<key>CFBundleIconFile</key><string>Margin</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.17.0</string>
<key>CFBundleVersion</key><string>27</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
scripts/sign-local.sh "$app"
scripts/verify-signing.sh "$app"
echo "Built $app"
