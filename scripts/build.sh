#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build=(swift build -c release)
if [[ "${MARGIN_UNIVERSAL:-0}" == 1 ]]; then build+=(--arch arm64 --arch x86_64); fi
"${build[@]}"
bin="$("${build[@]}" --show-bin-path)"
app="${MARGIN_APP_PATH:-${RELAY_APP_PATH:-dist/Margin.app}}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/Margin.iconset
swift scripts/icon.swift .build/Margin.iconset
iconutil -c icns .build/Margin.iconset -o "$app/Contents/Resources/Margin.icns"
cp "$bin/MacPad" "$app/Contents/MacOS/Margin"
if [[ "${MARGIN_UNIVERSAL:-0}" == 1 ]]; then
    # Remove linker debug records containing local source paths before signing.
    strip -S -x "$app/Contents/MacOS/Margin"
fi
resources="$app/Contents/Resources"
client="$HOME/Library/Application Support/Relay/GoogleClient.json"
rm -f "$resources/GoogleClient.json"
if [[ "${MARGIN_BUNDLE_GOOGLE_CLIENT:-1}" == 1 && -f "$client" ]]; then
    install -m 600 "$client" "$resources/GoogleClient.json"
fi
install -m 644 .build/checkouts/AppAuth-iOS/LICENSE "$resources/AppAuth-LICENSE.txt"
for bundle in "$bin"/AppAuth_*.bundle; do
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
