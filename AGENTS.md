# AGENTS.md

Guidelines for contributors and AI coding agents working on **Kalo** (`https://github.com/godruoyi/Kalo`).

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

## 2. Project Structure

- `Makefile` — primary entry point for building, running, testing, and releasing
- `app/Package.swift` — SwiftPM manifest (macOS 14.0+, executable target `Kalo`, no `.xcodeproj`)
- `app/Sources/Kalo/` — application source code (`AppKit` + `SwiftUI` + `EventKit`)
- `app/Sources/Kalo/Locales/` — UI translation tables (`ZH.swift`)
- `app/Resources/` — `Info.plist`, `Kalo.entitlements`, `AppIcon.icns`
- `app/scripts/` — signing, entitlement verification, i18n checking, and release packaging scripts
- `.github/workflows/` — macOS CI and notarized release pipelines

## 3. Required Checks Before Finishing Changes

Always run `make test` after modifying code, localization keys, or `Info.plist` / entitlements:

- `make i18n` (`app/scripts/check-i18n.swift`): ensures every `L.t("...")` / `L.f("...")` key in `app/Sources/Kalo/` exists in `Locales/ZH.swift`.
- `make entitlements` (`app/scripts/check-entitlements.sh`): ensures every protected usage description in `Info.plist` has its matching key enabled in `Kalo.entitlements`.
- `make selftest`: builds with `-DKALO_DEV` and runs `SelfTest.run()`.

## 4. Signing & Permissions Rules

- App identity is `Kalo` with Bundle ID `com.godruoyi.kalo`.
- Local builds (`make build` / `make run`) sign with the persistent self-signed certificate in `.signing/kalo.keychain-db` (`Kalo Local Signing`) so macOS TCC calendar permissions persist across rebuilds. Never commit `.signing/` or `.keychain-db` files.
- Release builds (`app/scripts/package-release.sh`) must always use Developer ID Application + Hardened Runtime + `Kalo.entitlements` + Apple notarization; never fall back to ad-hoc or self-signed identities for releases.
