#!/usr/bin/env bash
# Local release helper mirroring CI (.github/workflows/app-release.yml).
#
# Runs in dry-run mode by default: checks environment, resolves next version, and prints
# the plan without building, tagging, or pushing. Pass REAL=1 to execute:
#
#   make release                       # dry-run (auto-bump patch)
#   make release VERSION=0.2.0         # dry-run (explicit version)
#   REAL=1 make release                # real release (build arm64+amd64 -> Developer ID sign & notarize -> tag+push)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

APP_DIR="app"
DIST="$APP_DIR/build/dist"

VERSION=""
for arg in "$@"; do
  case "$arg" in
    --version=*) VERSION="${arg#--version=}" ;;
    -*) ;;
    *) [ -z "$VERSION" ] && VERSION="$arg" ;;
  esac
done
VERSION="${VERSION#v}"
REAL="${REAL:-0}"

step() { printf '\n\033[1m%s\033[0m\n' "$*"; }
info() { printf '   %s\n' "$*"; }
die() { printf '\033[31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

greater() {
  [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]
}

step "Kalo Local Release"
if [ "$REAL" = "1" ]; then
  printf '   Mode: \033[1;31mREAL (will build, sign, notarize, and tag)\033[0m\n'
else
  printf '   Mode: \033[1;33mdry-run\033[0m (re-run with REAL=1 after confirming)\n'
fi

step "Preflight Checks"
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  BRANCH="$(git branch --show-current 2>/dev/null || git rev-parse --abbrev-ref HEAD 2>/dev/null || echo '<unborn>')"
  info "Branch: $BRANCH"
  DIRTY="$(git status --porcelain)"
  if [ -n "$DIRTY" ] && [ "$REAL" = "1" ]; then
    printf '%s\n' "$DIRTY" | sed 's/^/     /'
    die "Working tree has uncommitted changes; commit or stash before releasing"
  fi
  LATEST="$(git tag --list 'v*' --sort=-v:refname | head -1 || true)"
else
  LATEST=""
fi
info "Latest tag: ${LATEST:-<none>}"

if [ -z "$VERSION" ]; then
  if [ -z "$LATEST" ]; then
    VERSION="0.1.0"
  else
    core="${LATEST#v}"
    IFS=. read -r maj min pat <<< "$core"
    if ! [[ "$maj" =~ ^[0-9]+$ && "$min" =~ ^[0-9]+$ && "$pat" =~ ^[0-9]+$ ]]; then
      die "Cannot auto-bump from tag $LATEST (expected vX.Y.Z)"
    fi
    VERSION="${maj}.${min}.$((pat + 1))"
  fi
fi
TAG="v${VERSION}"
info "Target version: ${VERSION} (tag: ${TAG})"

if [ -n "$LATEST" ] && ! greater "$VERSION" "${LATEST#v}"; then
  die "Version $VERSION must be greater than latest tag ${LATEST}"
fi

step "Signing & Notarization Credentials"
DEVID="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Developer ID Application/ {print $2; exit}' || true)"
if [ -n "${SIGN_IDENTITY:-}" ]; then DEVID="$SIGN_IDENTITY"; fi
if [ -n "$DEVID" ]; then info "Signing identity: $DEVID ✓"; else
  [ "$REAL" = "1" ] && die "No 'Developer ID Application' certificate found in keychain"
  info "⚠ No 'Developer ID Application' certificate in keychain (real release will fail)"
fi
if [ -n "${NOTARY_PROFILE:-}" ] || [ -n "${APPLE_API_KEY_ID:-}" ] || [ -n "${APPLE_ID:-}" ]; then
  info "Notarization credentials ✓"
else
  [ "$REAL" = "1" ] && die "Missing notarization credentials: set NOTARY_PROFILE, APPLE_API_KEY_*, or APPLE_ID / APPLE_APP_SPECIFIC_PASSWORD / APPLE_TEAM_ID"
  info "⚠ Missing notarization credentials (real release will fail): export NOTARY_PROFILE=kalo-notary"
fi

if [ "$REAL" != "1" ]; then
  step "Plan (skipped in dry-run)"
  info "1) make test"
  for a in arm64 amd64; do
    info "2) make build ARCH=$a VERSION=$VERSION && $APP_DIR/scripts/package-release.sh $a $DIST"
  done
  info "3) git tag -a $TAG -m \"Kalo $TAG\" && git push origin $TAG"
  printf '\n\033[33mDry-run complete; no changes were made.\033[0m To execute, run:\n   REAL=1 make release VERSION=%s\n\n' "$VERSION"
  exit 0
fi

step "1/3 Running tests"
make test

step "2/3 Building arm64 + amd64 with Developer ID signing & notarization"
mkdir -p "$DIST"
for a in arm64 amd64; do
  make -s build ARCH="$a" VERSION="$VERSION"
  "$APP_DIR/scripts/package-release.sh" "$a" "$DIST"
done

step "3/3 Tagging and pushing"
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git tag -a "$TAG" -m "Kalo $TAG"
  if git remote get-url origin >/dev/null 2>&1; then
    git push origin "$TAG"
  fi
fi

printf '\n\033[32m✓ Release %s complete; artifacts are in %s\033[0m\n' "$TAG" "$DIST"
