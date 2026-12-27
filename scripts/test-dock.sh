#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
folder="$(mktemp -d "$PWD/.build/dock-test.XXXXXX")"
trap 'rm -rf "$folder"' EXIT
swiftc Sources/MacPad/{DockLayout,DockWindows}.swift Tests/DockIntegration/main.swift -o "$folder/probe"
"$folder/probe" "$folder"
