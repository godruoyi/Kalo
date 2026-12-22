# Kalo

An open-source, native macOS menu bar clock, calendar, and one-click meeting launcher (inspired by [Dato](https://sindresorhus.com/dato)), built with Swift, AppKit, SwiftUI, and EventKit. No Xcode project file is required — run `make run` to build, sign, and launch locally.

Repository: https://github.com/godruoyi/Kalo

## Features

- **Customizable Menu Bar Display**: Mix and match the icon (dynamic date badge / calendar symbol / hidden), date (multiple formats), weekday (short / full), ISO week number (e.g. `W52`), clock (12/24-hour, AM/PM), seconds, monospaced digits to prevent jitter, custom `DateFormatter` strings, and an "up next" meeting countdown. Includes quick presets and live preview in Settings.
- **Pop-Down Month Calendar & Daily Agenda**: Fixed 6-row month grid with optional ISO week numbers, configurable first day of week (Monday / Sunday / System Default), and real calendar-colored event dots. Click any day to inspect its events (all-day, multi-day, expandable notes, attendee count, and "Open in Calendar").
- **One-Click Video Meeting Join**: Automatically detects meeting links in event URLs, locations, and notes (supporting **Google Meet**, **Zoom**, **Microsoft Teams**, **Webex**, **Feishu / Lark**, **Tencent Meeting / VooV**, **DingTalk**, **FaceTime**, **Whereby**, **Jitsi**, and more), highlights ongoing or upcoming meetings at the top, and supports one-click link copying and pre-meeting floating alerts.
- **World Clocks**: Track multiple cities and live time-zone offsets at the bottom of the popover and manage them in Settings.
- **Bilingual UI, Appearance & Login Item**: Instant English / Simplified Chinese switching, Light / Dark / System appearance, and Launch at Login via `SMAppService`.

## Requirements

- macOS 14.0+
- Xcode or Xcode Command Line Tools (Swift 5.9+ / 6.x)

## Common Commands

| Command | Description |
| --- | --- |
| `make run` | Build, sign with the local persistent certificate, and launch `app/build/Kalo.app` (stops any previous instance) |
| `make build` | Build and sign locally, producing `app/build/Kalo.app` |
| `make install` | Build and install to `/Applications/Kalo.app` |
| `make test` | Run the full check suite: `i18n` (translation coverage) + `entitlements` (plist parity) + `selftest` (unit checks) |
| `make dist` | Package `app/build/dist/Kalo-darwin-<arch>.{dmg,zip}` for the current architecture |
| `make icon` | Re-render and pack `app/Resources/AppIcon.icns` |
| `make release` | Local release helper (dry-run by default; pass `REAL=1` for arm64+amd64 build, Developer ID signing & notarization, and git tagging) |
| `make signing-info` | Inspect the signing identity and designated requirement of `Kalo.app` |
| `make cert-export` | Export the persistent local signing keychain |
| `make log` | Tail the runtime log (`~/Library/Logs/Kalo/Kalo.log`) |
| `make clean` | Remove build artifacts (preserves `.signing/` local certificate) |

## Code Signing & Release

### 1. Local Development Signing (Preserving Calendar Permissions)

macOS TCC (calendar access permission) binds to the app's **code signing identity**. Ad-hoc signing (`codesign -s -`) changes the `cdhash` on every rebuild, causing macOS to treat each build as a new app and reset calendar permissions.

`app/scripts/ensure-cert.sh` creates a persistent local self-signed certificate (`Kalo Local Signing`) in an isolated keychain at `.signing/kalo.keychain-db` without touching your login keychain (shared automatically across git worktrees):

- Created and unlocked automatically on the first `make build` / `make run`.
- Reused across subsequent builds so calendar permissions remain intact.
- **Do not delete `.signing/`**, or you will need to re-authorize Kalo under *System Settings › Privacy & Security › Calendars*.

### 2. Release Signing (Developer ID + Hardened Runtime + Apple Notarization)

Both CI (`.github/workflows/app-release.yml`) and local `REAL=1 make release` run `app/scripts/package-release.sh`:

1. Re-signs with **Developer ID Application**, enabling `--options runtime` (Hardened Runtime) and embedding `app/Resources/Kalo.entitlements` (including `com.apple.security.personal-information.calendars` so EventKit works under Hardened Runtime).
2. Verifies signature integrity, `anchor apple generic`, the `runtime` flag, and all required entitlements.
3. Creates and signs the `.dmg`.
4. Submits to Apple notarization via `xcrun notarytool submit --wait` and staples tickets to both `.dmg` and `.app`.
5. Validates Gatekeeper with `spctl --assess` and zips the stapled `.app`.

### 3. CI/CD Workflows & GitHub Secrets

- `.github/workflows/app-ci.yml`: Runs `make test` on PRs and uploads a downloadable `arm64` DMG/ZIP artifact.
- `.github/workflows/app-release.yml`: Triggered on push to `main` / `master` (or manually); auto-bumps `vX.Y.Z`, builds both `arm64` and `amd64` (cross-compiled on Apple Silicon runners), signs with Developer ID, notarizes, and publishes a GitHub Release with `SHA256SUMS`.

Configure the following repository secrets under **Settings › Secrets and variables › Actions** to enable automated signing and notarization:

| Secret | Description |
| --- | --- |
| `MAC_CERTIFICATE_P12` | Base64-encoded Developer ID Application `.p12` (`base64 -i DeveloperID.p12 \| pbcopy`) |
| `MAC_CERTIFICATE_PASSWORD` | Export password for the `.p12` |
| `APPLE_API_KEY_P8` | App Store Connect API `.p8` private key contents (recommended) |
| `APPLE_API_KEY_ID` | App Store Connect API Key ID |
| `APPLE_API_ISSUER` | App Store Connect API Issuer ID |
| `APPLE_ID` / `APPLE_APP_SPECIFIC_PASSWORD` / `APPLE_TEAM_ID` | Optional fallback when not using an API Key |

For local releases, store your `notarytool` credentials once:

```bash
xcrun notarytool store-credentials kalo-notary \
  --key AuthKey_XXXXXX.p8 --key-id <KEY_ID> --issuer <ISSUER_ID>

NOTARY_PROFILE=kalo-notary REAL=1 make release
```
