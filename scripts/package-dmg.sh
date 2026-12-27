#!/bin/bash
# Local preview release. Requires uv and the macOS developer command line tools.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/dmg dist
app=.build/dmg/Margin.app
if [[ -e "$app" ]]; then mv "$app" "$(mktemp -d .build/dmg/old.XXXXXX)/"; fi
MARGIN_APP_PATH="$app" MARGIN_UNIVERSAL=1 MARGIN_BUNDLE_GOOGLE_CLIENT=0 scripts/build.sh
test ! -e "$app/Contents/Resources/GoogleClient.json"
if LC_ALL=C grep -aq '/Users/' "$app/Contents/MacOS/Margin"; then
    echo "Unexpected local paths in executable" >&2
    exit 1
fi
archs="$(lipo -archs "$app/Contents/MacOS/Margin")"
[[ "$archs" == *arm64* && "$archs" == *x86_64* ]]
swift scripts/dmg/background.swift
uvx --from dmgbuild==2.0.0 dmgbuild -s scripts/dmg/dmg.py Margin .build/dmg/Margin.dmg
hdiutil verify .build/dmg/Margin.dmg
mv .build/dmg/Margin.dmg dist/Margin.dmg
(cd dist && shasum -a 256 Margin.dmg > Margin.dmg.sha256)
