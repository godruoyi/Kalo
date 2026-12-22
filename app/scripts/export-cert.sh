#!/bin/bash
# Exports the persistent local signing keychain (for migrating machines or CI usage).
#
# Usage:
#   app/scripts/export-cert.sh [output.keychain-db]
#   make cert-export
set -euo pipefail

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

if [ ! -f "$KC" ]; then
  echo "✗ Signing keychain not found: $KC" >&2
  echo "  Run 'make build' (or 'make run') once to generate the certificate." >&2
  exit 1
fi

OUT="${1:-$REPO_ROOT/app/build/Kalo-Local-Signing.keychain-db}"
mkdir -p "$(dirname "$OUT")"
cp "$KC" "$OUT"
chmod 600 "$OUT"
base64 -i "$OUT" -o "$OUT.b64"

FP="$(security find-identity -p codesigning "$KC" | awk '/ 1\)/{print $2; exit}')"
echo "✓ Exported: $OUT"
echo "✓ Base64:   $OUT.b64"
echo "  Certificate SHA-1: $FP"
echo
echo "Warning: $OUT and $OUT.b64 contain a private key. Never commit them to git."
