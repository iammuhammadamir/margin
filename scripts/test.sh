#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
plugin="$(dirname "$(xcrun --find swiftc)")/../lib/swift/host/plugins/testing/libTestingMacros.dylib"
args=()
if [[ -f "$plugin" ]]; then args=(-Xswiftc -load-plugin-library -Xswiftc "$plugin"); fi
swift test "${args[@]}"
swift build
"$(swift build --show-bin-path)/MacPad" --smoke-test
scripts/test-signing.sh
