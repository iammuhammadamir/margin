#!/bin/bash
# Prepare the public, offline-buildable source package from committed files.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
version="$(git show HEAD:scripts/build.sh | sed -n 's|.*ShortVersionString</key><string>\([^<]*\).*|\1|p')"
test -n "$version"
root="$tmp/Margin-$version"
mkdir -p "$root/AppAuth-iOS"
git archive HEAD Package.swift Package.resolved Sources Tests scripts | tar -xf - -C "$root"
revision="$(python3 -c 'import json,sys; print(next(p["state"]["revision"] for p in json.load(open(sys.argv[1]))["pins"] if p["identity"]=="appauth-ios"))' "$root/Package.resolved")"
git -C .build/checkouts/AppAuth-iOS archive "$revision" Package.swift Sources LICENSE | tar -xf - -C "$root/AppAuth-iOS"
python3 - "$root" <<'PY'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
client = json.loads((Path.home() / "Library/Application Support/Relay/GoogleClient.json").read_text())["installed"]
if client["project_id"] != "relay-notebook" or not client["client_id"].endswith(".apps.googleusercontent.com") or not client["client_secret"]:
    raise SystemExit("Expected the Margin desktop OAuth client")
public = {k: client[k] for k in ("client_id", "client_secret")}
(root / "GoogleClient.json").write_text(json.dumps({"installed": public}))
PY
archive="dist/Margin-$version.tar.gz"
COPYFILE_DISABLE=1 tar -czf "$archive" -C "$tmp" "Margin-$version"
shasum -a 256 "$archive"
