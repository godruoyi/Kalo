#!/bin/bash
# Packages an already-built app/build/Kalo.app into a signed and notarized release:
#   Developer ID re-sign (Hardened Runtime + entitlements) -> verify -> dmg -> sign dmg
#   -> notarize -> staple (dmg + app) -> Gatekeeper assessment -> zip
#
# Both CI (app-build-macos.yml) and local `make release` invoke this script so release
# signing stays identical everywhere.
#
# Usage: app/scripts/package-release.sh <arch> <out-dir>
#   Outputs: <out-dir>/Kalo-darwin-<arch>.dmg / .zip
#
# Signing identity: $SIGN_IDENTITY (defaults to the first "Developer ID Application" in keychain).
# Notarization credentials (in priority order, supply one set):
#   NOTARY_PROFILE                                         Recommended locally: profile stored via `xcrun notarytool store-credentials`
#   APPLE_API_KEY_P8 + APPLE_API_KEY_ID + APPLE_API_ISSUER App Store Connect API key (.p8 contents)
#   APPLE_API_KEY_PATH + APPLE_API_KEY_ID + APPLE_API_ISSUER Same as above, via .p8 file path
#   APPLE_ID + APPLE_APP_SPECIFIC_PASSWORD + APPLE_TEAM_ID Apple ID + app-specific password
#
# Never fall back to self-signed / ad-hoc signing: changing the release identity resets
# macOS calendar permissions for all existing users.
set -euo pipefail

ARCH="${1:?usage: package-release.sh <arm64|amd64> <out-dir>}"
OUT="${2:?usage: package-release.sh <arm64|amd64> <out-dir>}"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_NAME="Kalo"
BUNDLE_ID="com.godruoyi.kalo"
APP="$APP_DIR/build/$APP_NAME.app"
ENTITLEMENTS="$APP_DIR/Resources/Kalo.entitlements"

die() { echo "::error::$*" >&2; echo "✗ $*" >&2; exit 1; }

[ -d "$APP" ] || die "Missing ${APP}; run 'make build ARCH=$ARCH' first"
[ -f "$ENTITLEMENTS" ] || die "Missing $ENTITLEMENTS"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# ---- Architecture ----
case "$ARCH" in
  amd64) LARCH=x86_64 ;;
  arm64) LARCH=arm64 ;;
  *) die "Unknown architecture: $ARCH" ;;
esac
BIN="$APP/Contents/MacOS/$APP_NAME"
lipo -info "$BIN"
lipo "$BIN" -verify_arch "$LARCH" || die "Binary architecture mismatch for $ARCH"

# ---- Signing identity ----
IDENTITY="${SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
  IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')"
fi
[ -n "$IDENTITY" ] || die "No 'Developer ID Application' certificate found in keychain (check: security find-identity -v -p codesigning)"
echo "==> signing as: $IDENTITY"

# ---- Notarization credentials ----
if [ -n "${NOTARY_PROFILE:-}" ]; then
  AUTH=(--keychain-profile "$NOTARY_PROFILE")
elif [ -n "${APPLE_API_KEY_P8:-}" ] || [ -n "${APPLE_API_KEY_PATH:-}" ]; then
  [ -n "${APPLE_API_KEY_ID:-}" ] && [ -n "${APPLE_API_ISSUER:-}" ] \
    || die "API key notarization requires APPLE_API_KEY_ID and APPLE_API_ISSUER"
  KEY="${APPLE_API_KEY_PATH:-}"
  if [ -z "$KEY" ]; then
    KEY="$TMP/AuthKey.p8"
    printf '%s\n' "$APPLE_API_KEY_P8" > "$KEY"
    chmod 600 "$KEY"
  fi
  AUTH=(--key "$KEY" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER")
elif [ -n "${APPLE_ID:-}" ]; then
  [ -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ] && [ -n "${APPLE_TEAM_ID:-}" ] \
    || die "Apple ID notarization requires APPLE_APP_SPECIFIC_PASSWORD and APPLE_TEAM_ID"
  AUTH=(--apple-id "$APPLE_ID" --password "$APPLE_APP_SPECIFIC_PASSWORD" --team-id "$APPLE_TEAM_ID")
else
  die "Missing notarization credentials: set NOTARY_PROFILE, APPLE_API_KEY_*, or APPLE_ID / APPLE_APP_SPECIFIC_PASSWORD / APPLE_TEAM_ID"
fi

staple() {
  for i in 1 2 3 4 5; do
    xcrun stapler staple "$1" && return 0
    echo "staple $1 failed (try $i), retrying in $((i * 20))s"
    sleep $((i * 20))
  done
  return 1
}

# ---- 1. Re-sign app with Developer ID ----
codesign --force --options runtime --timestamp \
  --entitlements "$ENTITLEMENTS" --identifier "$BUNDLE_ID" \
  --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

# ---- 2. Verify signature metadata ----
DR="$(codesign -d -r- "$APP" 2>&1 | grep 'designated =>' | tail -n 1)"
echo "$DR"
echo "$DR" | grep -q 'anchor apple generic' || die "Signature is not Developer ID (missing 'anchor apple generic' in designated requirement)"
echo "$DR" | grep -q "identifier \"$BUNDLE_ID\"" || die "Signed identifier does not match $BUNDLE_ID"

FLAGS="$(codesign -dvv "$APP" 2>&1 | grep -oE 'flags=0x[0-9a-f]+\([^)]*\)' | head -n 1 || true)"
echo "   $FLAGS"
echo "$FLAGS" | grep -q 'runtime' || die "Hardened Runtime is not enabled (notarization will be rejected)"

{ codesign -d --entitlements - --xml "$APP" 2>/dev/null; codesign -d --entitlements - "$APP" 2>/dev/null; } > "$TMP/signed.txt" || true
for key in $(plutil -convert json -o - "$ENTITLEMENTS" | python3 -c 'import json,sys; print("\n".join(json.load(sys.stdin)))'); do
  grep -qF "$key" "$TMP/signed.txt" || die "Signed binary is missing entitlement: ${key}"
  echo "   entitlement ✓ $key"
done

# ---- 3. dmg ----
DMG="$OUT/$APP_NAME-darwin-$ARCH.dmg"
STAGE="$TMP/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
codesign --force --timestamp --sign "$IDENTITY" "$DMG"

# ---- 4. Notarize + staple ----
echo "==> notarizing $DMG"
RES="$(xcrun notarytool submit "$DMG" "${AUTH[@]}" --wait --timeout 30m --output-format json || true)"
echo "$RES"
json_field() { echo "$RES" | python3 -c "import json,sys
try: print(json.load(sys.stdin).get('$1',''))
except Exception: print('')"; }
ID="$(json_field id)"
STATUS="$(json_field status)"
if [ "$STATUS" != "Accepted" ]; then
  [ -n "$ID" ] && xcrun notarytool log "$ID" "${AUTH[@]}" || true
  die "Notarization status: ${STATUS} (${ARCH})"
fi
staple "$DMG"
staple "$APP"

spctl --assess --type execute --verbose=2 "$APP"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
xcrun stapler validate "$APP"

# ---- 5. zip ----
ZIP="$OUT/$APP_NAME-darwin-$ARCH.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

ls -lh "$DMG" "$ZIP"
echo "✓ $ARCH: Developer ID signed + notarized"
