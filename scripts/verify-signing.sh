#!/bin/bash
# A valid signature alone does not guarantee that macOS will recognize an update.
set -euo pipefail
app="${1:?Expected path to Margin.app}"
fingerprint="$(tr 'A-F' 'a-f' < "$HOME/Library/Application Support/Relay/Signing/fingerprint")"
[[ "$fingerprint" =~ ^[0-9a-f]{40}$ ]] || { echo "Invalid Margin signing fingerprint" >&2; exit 1; }
expected="identifier \"local.focusnotepad.Relay\" and certificate leaf = H\"$fingerprint\""
# Check both the current signature and the rule macOS would save for the next update.
actual="$(codesign -dr- "$app" 2>&1 | sed -En 's/^(# )?designated => //p')"
if [[ "$actual" != "$expected" ]] || ! codesign --verify --strict -R="$expected" "$app"; then
    echo "Margin failed signing verification. Check docs/dock-accessibility.md before installing." >&2
    exit 1
fi
