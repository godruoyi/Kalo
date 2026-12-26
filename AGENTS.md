# AGENTS.md

Complete engineering guide for contributors and AI coding agents working on **Kalo** (`https://github.com/godruoyi/Kalo`).

---

## 1. Language Policy (Open-Source Standard)

Kalo is a public open-source project. **All repository artifacts must be written in clear, idiomatic English**, including:

- Swift source code, identifiers, comments, docstrings, and log messages
- Shell scripts, Swift utility scripts, CLI stdout/stderr messages, and `Makefile` comments/output
- XML/plist comments (e.g. `Info.plist`, `Kalo.entitlements`)
- GitHub Actions workflows (`.github/workflows/*`)
- Documentation (`README.md`, `docs/*`, `AGENTS.md`)
- Git commit messages, PR titles/descriptions, and release notes

### Allowed Non-English Exceptions
Non-English text is **only** permitted for user-facing localization and explicit i18n handling:
1. Localized string tables under `app/Sources/Kalo/Locales/` (e.g. `ZH.swift`)
2. Native language labels in the language picker (`app/Sources/Kalo/Localization.swift`, e.g. `"简体中文"`)
3. Locale-specific runtime formatting strings (e.g. `zh-Hans` week/countdown formatting in `MenuBarFormatter.swift`)
4. Explicit i18n test fixtures in `app/Sources/Kalo/SelfTest.swift`

Never introduce non-English comments, error messages, script prompts, or documentation outside these exceptions.

---

## 2. Project Structure

- `Makefile` — primary entry point for building, running, testing, generating assets, and releasing
- `app/Package.swift` — SwiftPM manifest (macOS 14.0+, executable target `Kalo`, no `.xcodeproj`)
- `app/Sources/Kalo/` — application source code (`AppKit` + `SwiftUI` + `EventKit`)
  - `Locales/ZH.swift` — Simplified Chinese UI translation table
  - `Icon.swift` — `#if KALO_DEV` AppIcon `.iconset` renderer
  - `Screenshots.swift` — `#if KALO_DEV` Dark-mode README screenshot renderer
  - `SelfTest.swift` — `#if KALO_DEV` unit test runner
- `app/Resources/` — `Info.plist`, `Kalo.entitlements`, `AppIcon.icns`
- `app/scripts/` — signing, entitlement verification, i18n checking, and release packaging scripts
- `.github/workflows/` — macOS CI (`app-ci.yml`), reusable build (`app-build-macos.yml`), and notarized release (`app-release.yml`)
- `docs/` — product roadmap (`docs/roadmap.md`) and README screenshots (`docs/screenshots/`)

---

## 3. Requirements & Development Commands

### Requirements
- macOS 14.0+
- Xcode or Xcode Command Line Tools (Swift 5.9+ / 6.x)

### Quick Start
```bash
git clone git@github.com:godruoyi/Kalo.git
cd Kalo
make run
```

### Makefile Targets

| Command | Description |
| --- | --- |
| `make run` | Build, sign with the local persistent certificate, and launch `app/build/Kalo.app` (stops any previous instance) |
| `make build` | Build and sign locally, producing `app/build/Kalo.app` (`ARCH=amd64` cross-compiles Intel) |
| `make install` | Build and install to `/Applications/Kalo.app` |
| `make test` | Run the full check suite: `i18n` + `entitlements` + `selftest` |
| `make dist` | Package `app/build/dist/Kalo-darwin-<arch>.{dmg,zip}` for the current architecture |
| `make icon` | Re-render and pack `app/Resources/AppIcon.icns` |
| `make screenshots` | Re-render Dark-mode documentation screenshots into `docs/screenshots/` |
| `make release` | Local release helper (dry-run by default; pass `REAL=1` to build, sign, notarize, and tag) |
| `make signing-info` | Inspect the signing identity and designated requirement of `Kalo.app` |
| `make cert-export` | Export the persistent local signing keychain |
| `make log` | Tail the runtime log (`~/Library/Logs/Kalo/Kalo.log`) |
| `make clean` | Remove build artifacts (preserves `.signing/` local certificate) |

---

## 4. Required Checks Before Finishing Changes

Always run `make test` after modifying code, localization keys, or `Info.plist` / entitlements:

- `make i18n` (`app/scripts/check-i18n.swift`): verifies every `L.t("...")` / `L.f("...")` key in `app/Sources/Kalo/` exists in `Locales/ZH.swift`.
- `make entitlements` (`app/scripts/check-entitlements.sh`): verifies every protected usage description in `Info.plist` has its matching key set to `true` in `Kalo.entitlements`.
- `make selftest`: compiles with `-DKALO_DEV` and runs `SelfTest.run()`.

### Documentation Screenshots (`make screenshots` / `Screenshots.swift`)

When modifying `PopoverView` height (e.g., adding banners, holiday strips, extra rows, or lunar labels) or updating `Screenshots.swift`:

- **Never hardcode a fixed popover canvas height that can be exceeded by live content.** Always derive `popover-dark.png` height from `measureHeight(of: PopoverView(...))` + menu bar height + chrome shadow padding + bottom margin.
- **Keep `render(...)` top-aligned (`alignment: .top`)** and use negative `.padding(.top, ...)` rather than `.offset(y: ...)` for `PopoverChromeView` shadow overlap. SwiftUI's default `.center` frame alignment pushes the top menu bar off-screen whenever a `VStack` exceeds the frame height.
- Visually inspect `docs/screenshots/popover-dark.png` after `make screenshots` to verify the top menu bar strip has clean top padding and is never clipped.

---

## 5. Code Signing, Permissions & Release Pipeline

App identity is `Kalo` with Bundle ID `com.godruoyi.kalo`.

### 5.1 Local Development Signing (Preserving TCC Calendar Permissions)

macOS TCC binds calendar access to the app's **code signing identity**. Ad-hoc signing (`codesign -s -`) changes the `cdhash` on every rebuild, causing macOS to treat each build as a new app and reset calendar permissions.

`app/scripts/ensure-cert.sh` creates a persistent local self-signed certificate (`Kalo Local Signing`) in an isolated keychain at `.signing/kalo.keychain-db` without touching the user's login keychain (automatically shared across git worktrees):

- Created and unlocked automatically on the first `make build` / `make run`.
- Reused across rebuilds so macOS calendar permissions persist.
- **Never commit `.signing/` or `*.keychain-db` files**, and avoid deleting `.signing/` locally unless you want to re-authorize under *System Settings › Privacy & Security › Calendars*.

### 5.2 Release Signing (Developer ID + Hardened Runtime + Apple Notarization)

Both CI (`.github/workflows/app-release.yml`) and local `REAL=1 make release` invoke `app/scripts/package-release.sh`:

1. Re-signs with **Developer ID Application**, enabling `--options runtime` (Hardened Runtime) and embedding `app/Resources/Kalo.entitlements` (including `com.apple.security.personal-information.calendars` so EventKit works under Hardened Runtime).
2. Verifies signature integrity, `anchor apple generic`, the `runtime` flag, and all required entitlements.
3. Creates and signs the `.dmg`.
4. Submits to Apple notarization via `xcrun notarytool submit --wait` and staples tickets to both `.dmg` and `.app`.
5. Validates Gatekeeper with `spctl --assess` and zips the stapled `.app`.

Never fall back to ad-hoc or self-signed identities for release builds; changing the release signing identity resets calendar permissions for all existing users.

### 5.3 CI/CD Workflows & GitHub Secrets

- `.github/workflows/app-ci.yml`: Runs `make test` on pull requests and uploads a downloadable `arm64` DMG/ZIP artifact.
- `.github/workflows/app-release.yml`: Triggered on push to `master` / `main` (or manual dispatch); auto-bumps `vX.Y.Z`, builds both `arm64` and `amd64` (cross-compiled on Apple Silicon runners), signs with Developer ID, notarizes, and publishes a GitHub Release with `SHA256SUMS`.

Configure the following repository secrets under **Settings › Secrets and variables › Actions**:

| Secret | Description |
| --- | --- |
| `MAC_CERTIFICATE_P12` | Base64-encoded Developer ID Application `.p12` (`base64 -i DeveloperID.p12 \| pbcopy`) |
| `MAC_CERTIFICATE_PASSWORD` | Export password for the `.p12` |
| `APPLE_API_KEY_P8` | Raw App Store Connect API `.p8` private key contents (recommended; not base64) |
| `APPLE_API_KEY_ID` | App Store Connect API Key ID |
| `APPLE_API_ISSUER` | App Store Connect API Issuer ID |
| `APPLE_ID` / `APPLE_APP_SPECIFIC_PASSWORD` / `APPLE_TEAM_ID` | Optional fallback when not using an API Key |

For local releases, store `notarytool` credentials once:

```bash
xcrun notarytool store-credentials kalo-notary \
  --key AuthKey_XXXXXX.p8 --key-id <KEY_ID> --issuer <ISSUER_ID>

NOTARY_PROFILE=kalo-notary REAL=1 make release
```
