#!/bin/bash
# Creates and unlocks a persistent local self-signed code signing certificate so every local
# build preserves the same signing identity and macOS TCC calendar permissions do not reset.
#
# The certificate lives in an isolated keychain under .signing/ (never touches the login
# keychain). Do not delete it.
#
# Directory resolution order:
#   1. $KALO_SIGNING_DIR (CI or custom path)
#   2. .signing/ at the git common-dir repo root (shared across git worktrees)
#   3. .signing/ at the current repo root
set -euo pipefail

NAME="Kalo Local Signing"
KEYCHAIN_PASS="${KALO_KEYCHAIN_PASSWORD:-kalo-local}"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

if [ -n "${KALO_SIGNING_DIR:-}" ]; then
  DIR="$KALO_SIGNING_DIR"
else
  COMMON="$(git -C "$REPO_ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  if [ -n "$COMMON" ]; then
    DIR="$(dirname "$COMMON")/.signing"
  else
    DIR="$REPO_ROOT/.signing"
  fi
fi
KC="$DIR/kalo.keychain-db"

mkdir -p "$DIR"

if [ ! -f "$KC" ]; then
  echo "==> First build: creating local signing certificate ${NAME}" >&2
  security create-keychain -p "$KEYCHAIN_PASS" "$KC"
  security set-keychain-settings "$KC"
  security unlock-keychain -p "$KEYCHAIN_PASS" "$KC"

  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
    -out "$TMP/id.p12" -passout "pass:$KEYCHAIN_PASS" -name "$NAME"
  security import "$TMP/id.p12" -k "$KC" -P "$KEYCHAIN_PASS" \
    -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s \
    -k "$KEYCHAIN_PASS" "$KC" >/dev/null
fi

security unlock-keychain -p "$KEYCHAIN_PASS" "$KC"

# codesign only searches keychains in the user search list; append the project keychain if needed (without modifying the login keychain).
if ! security list-keychains -d user | grep -q "$KC"; then
  # shellcheck disable=SC2046
  security list-keychains -d user -s $(security list-keychains -d user | tr -d '"') "$KC"
fi

# Print certificate SHA-1 fingerprint for Makefile codesign invocation.
security find-identity -p codesigning "$KC" | awk '/ 1\)/{print $2; exit}'
