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
git archive HEAD LICENSE Package.swift Package.resolved Sources Tests scripts | tar -xf - -C "$root"
revision="$(python3 -c 'import json,sys; print(next(p["state"]["revision"] for p in json.load(open(sys.argv[1]))["pins"] if p["identity"]=="appauth-ios"))' "$root/Package.resolved")"
git -C .build/checkouts/AppAuth-iOS archive "$revision" Package.swift Sources LICENSE | tar -xf - -C "$root/AppAuth-iOS"
archive="dist/Margin-$version.tar.gz"
python3 - "$root" "$archive" <<'PY'
import gzip, json, sys, tarfile
from pathlib import Path
root = Path(sys.argv[1])
client = json.loads((Path.home() / "Library/Application Support/Relay/GoogleClient.json").read_text())["installed"]
if client["project_id"] != "relay-notebook" or not client["client_id"].endswith(".apps.googleusercontent.com") or not client["client_secret"]:
    raise SystemExit("Expected the Margin desktop OAuth client")
public = {k: client[k] for k in ("client_id", "client_secret")}
(root / "GoogleClient.json").write_text(json.dumps({"installed": public}))

# Use a fixed header format without PAX extensions, file owners or local dates.
def normalize(entry):
    if not (entry.isfile() or entry.isdir()):
        raise ValueError("Unexpected archive entry: " + entry.name)
    entry.uid = entry.gid = entry.mtime = 0
    entry.uname = entry.gname = ""
    entry.mode = 0o755 if entry.isdir() or entry.mode & 0o111 else 0o644
    return entry

with gzip.GzipFile(sys.argv[2], "wb", mtime=0) as compressed:
    with tarfile.open(fileobj=compressed, mode="w", format=tarfile.USTAR_FORMAT) as out:
        out.add(root, arcname=root.name, filter=normalize)

with tarfile.open(sys.argv[2]) as check:
    for item in check:
        if any((item.uid, item.gid, item.uname, item.gname, item.mtime, item.pax_headers)):
            raise SystemExit("Unexpected metadata: " + item.name)
PY
shasum -a 256 "$archive"
