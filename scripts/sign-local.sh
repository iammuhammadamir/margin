#!/bin/bash
# Local development builds only. Keep a certificate-based identity across updates
# without installing a trusted root or adding a key to the login keychain.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
app="${1:?Expected path to Margin.app}"
base="$HOME/Library/Application Support/Relay"
identity="$base/Signing"
mkdir -p "$base"
scratch="$(mktemp -d "$base/.sign.XXXXXX")"
temporary="$scratch/bootstrap.keychain-db"
keychain="$identity/Relay.keychain-db"

cleanup() {
    if [[ -f "$temporary" ]]; then security delete-keychain "$temporary" >/dev/null; fi
    if [[ -f "$scratch/build.keychain-db" ]]; then security lock-keychain "$scratch/build.keychain-db" >/dev/null || true; fi
    rm -r "$scratch"
}
trap cleanup EXIT

if [[ ! -d "$identity" ]]; then
    mkdir "$scratch/Signing"
    cat > "$scratch/openssl.cnf" <<'CONF'
[req]
distinguished_name = name
prompt = no
x509_extensions = code
[name]
CN = Margin Local Development
[code]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF
    openssl req -new -newkey rsa:3072 -x509 -sha256 -days 3650 -nodes \
        -keyout "$scratch/key" -out "$scratch/cert" -config "$scratch/openssl.cnf"
    openssl x509 -in "$scratch/cert" -fingerprint -sha1 -noout | cut -d= -f2 | tr -d : > "$scratch/Signing/fingerprint"
    openssl rand -hex 32 > "$scratch/Signing/unlock"
    password="$(cat "$scratch/Signing/unlock")"
    security create-keychain -p "$password" "$temporary"
    security import "$scratch/cert" -k "$temporary" -t cert
    security import "$scratch/key" -k "$temporary" -t priv -x -T /usr/bin/codesign
    security set-key-partition-list -S apple-tool: -s -k "$password" "$temporary" >/dev/null
    security lock-keychain "$temporary"
    # Remove only the temporary entry from the search list. Sign with an
    # explicit, private copy so the user's keychain search order is unchanged.
    cp "$temporary" "$scratch/Signing/Relay.keychain-db"
    security delete-keychain "$temporary"
    mv "$scratch/Signing" "$identity"
fi

# Never fall back to ad hoc signing if the saved identity is unavailable.
fingerprint="$(cat "$identity/fingerprint")"
[[ "$fingerprint" =~ ^[0-9A-Fa-f]{40}$ ]]
cp "$keychain" "$scratch/build.keychain-db"
security unlock-keychain -p "$(cat "$identity/unlock")" "$scratch/build.keychain-db"
codesign --force --sign "$fingerprint" --keychain "$scratch/build.keychain-db" --timestamp=none "$app"
