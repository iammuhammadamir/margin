#!/bin/bash
# Exercise the release packaging path without replacing or launching Margin.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
work="$(mktemp -d "$PWD/.build/signing-test.XXXXXX")"
trap 'rm -r "$work"' EXIT
export HOME="$work/home"
mkdir -p "$HOME"
first="$work/before/Margin.app"
next="$work/after/Margin.app"

fail() { echo "FAIL: $*" >&2; exit 1; }
# codesign prefixes an implicit ad hoc requirement with "# ".
requirement() { codesign -dr- "$1" 2>&1 | sed -En 's/^(# )?designated => //p'; }
code_hash() { codesign -dvvv "$1" 2>&1 | sed -n 's/^CDHash=//p'; }

MARGIN_APP_PATH="$first" scripts/build.sh
scripts/verify-signing.sh "$first"
info="$first/Contents/Info.plist"
for field in CFBundleName CFBundleDisplayName CFBundleExecutable CFBundleIconFile; do
    [[ "$(plutil -extract "$field" raw "$info")" == Margin ]] || fail "wrong $field"
done
[[ -x "$first/Contents/MacOS/Margin" && -f "$first/Contents/Resources/Margin.icns" ]] || fail "missing Margin executable or icon"
[[ "$(plutil -extract CFBundleIdentifier raw "$info")" == local.focusnotepad.Relay ]] || fail "lost Relay update identity"
original="$(requirement "$first")"
[[ -n "$original" ]] || fail "missing original designated requirement"

# Info.plist is sealed by the signature. Change it so the test cannot pass by
# comparing two identical builds, even when swift build reuses its output.
ditto "$first" "$next"
plist="$next/Contents/Info.plist"
version="$(plutil -extract CFBundleVersion raw "$plist")"
plutil -replace CFBundleVersion -string "$((version + 1))" "$plist"
scripts/sign-local.sh "$next"
scripts/verify-signing.sh "$next"
before="$(code_hash "$first")"
after="$(code_hash "$next")"
[[ -n "$before" && -n "$after" && "$before" != "$after" ]] || fail "expected distinct signed builds"
updated="$(requirement "$next")"
[[ "$updated" == "$original" ]] || fail "the update changed Margin's signing identity"
codesign --verify --strict -R="$original" "$next"
codesign --verify --strict -R="$updated" "$first"
echo "PASS: distinct Margin builds satisfy one another's signing requirements"

# A missing keychain must fail the build instead of silently signing ad hoc.
mv "$HOME/Library/Application Support/Relay/Signing/Relay.keychain-db" "$work/saved.keychain-db"
if scripts/sign-local.sh "$next" >"$work/missing-keychain.log" 2>&1; then
    fail "signing succeeded without the original keychain"
fi
echo "PASS: missing signing keychain stops the update"

# Reproduce the original bug. Both ad hoc builds pass ordinary verification,
# but the old permission is tied to the exact hash of the first one.
for app in "$first" "$next"; do
    codesign --force --sign - "$app"
    codesign --verify --strict "$app"
done
old_rule="$(requirement "$first")"
[[ "$old_rule" == cdhash* ]] || fail "expected a hash-bound ad hoc requirement"
codesign --verify --strict -R="$old_rule" "$first"
if codesign --verify --strict -R="$old_rule" "$next" 2>/dev/null; then
    fail "ad hoc update unexpectedly matched the previous build"
fi
if scripts/verify-signing.sh "$next" 2>/dev/null; then
    fail "release verification accepted ad hoc signing"
fi
echo "PASS: release verification rejects the ad hoc update that lost Accessibility access"
