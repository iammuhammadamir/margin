#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
uv sync --project agent --frozen
swift build
agent/.venv/bin/python -I agent/test_mcp.py "$(swift build --show-bin-path)/MacPad"
