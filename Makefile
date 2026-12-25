# Kalo macOS Menu Bar Calendar App
# Source code, resources, and scripts live under app/; see .github/workflows/app-*.yml for CI.

APP_NAME  := Kalo
BUNDLE_ID := com.godruoyi.kalo
APP_DIR   := app
APP       ?= $(APP_DIR)/build/$(APP_NAME).app
DIST      := $(APP_DIR)/build/dist
LOG       := $(HOME)/Library/Logs/$(APP_NAME)/$(APP_NAME).log

# Target architecture: host by default; pass ARCH=amd64 to cross-compile for Intel (supported natively by macOS SDK).
HOST_ARCH  := $(shell uname -m | sed 's/x86_64/amd64/')
ARCH       ?= $(HOST_ARCH)
SWIFT_ARCH := $(if $(filter $(ARCH),$(HOST_ARCH)),,--arch $(if $(filter amd64,$(ARCH)),x86_64,$(ARCH)))

SWIFT_DEV  := $(if $(DEV),-Xswiftc -DKALO_DEV,)
SWIFT      := swift build --package-path $(APP_DIR) -c release --disable-sandbox $(SWIFT_ARCH) $(SWIFT_DEV)

# Version defaults to the latest v* git tag; falls back to Info.plist if no tag exists.
VERSION      ?= $(shell git describe --tags --abbrev=0 --match 'v*' 2>/dev/null | sed 's/^v//')
VERSION_NOTE := $(if $(filter command line,$(origin VERSION)),specified via CLI,from latest tag)

.PHONY: build run install log clean selftest test i18n entitlements icon screenshots cert-export signing-info dist release

build:
	$(SWIFT)
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp "$$($(SWIFT) --show-bin-path)/$(APP_NAME)" $(APP)/Contents/MacOS/$(APP_NAME)
	cp $(APP_DIR)/Resources/Info.plist $(APP)/Contents/Info.plist
	@if [ -n "$(VERSION)" ]; then \
		/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $(VERSION)" "$(APP)/Contents/Info.plist"; \
		/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(VERSION)" "$(APP)/Contents/Info.plist"; \
		echo "   Version -> $(VERSION) ($(VERSION_NOTE))"; \
	else \
		echo "   No local v* tag found; keeping version from Info.plist"; \
	fi
	@if [ -f $(APP_DIR)/Resources/AppIcon.icns ]; then cp $(APP_DIR)/Resources/AppIcon.icns $(APP)/Contents/Resources/; fi
	@if [ -d $(APP_DIR)/Resources/MeetingGuides ]; then \
		mkdir -p $(APP)/Contents/Resources/MeetingGuides; \
		cp $(APP_DIR)/Resources/MeetingGuides/* $(APP)/Contents/Resources/MeetingGuides/; \
	fi
	@HASH="$$(./$(APP_DIR)/scripts/ensure-cert.sh)"; \
	if [ -z "$$HASH" ]; then echo "✗ Signing certificate not found; see README for troubleshooting"; exit 1; fi; \
	codesign --force --sign "$$HASH" --identifier $(BUNDLE_ID) --timestamp=none $(APP)
	@echo "✓ Built $(APP)"

run: build
	-@pkill -x $(APP_NAME) 2>/dev/null; sleep 0.3
	open $(APP)

install: build
	rm -rf /Applications/$(APP_NAME).app
	cp -R $(APP) /Applications/
	@echo "✓ Installed to /Applications/$(APP_NAME).app"

log:
	@mkdir -p "$$(dirname "$(LOG)")"; touch "$(LOG)"
	tail -n 200 -f "$(LOG)"

# Package current architecture into app/build/dist: Kalo-darwin-<arch>.{dmg,zip}
dist: build
	@mkdir -p $(DIST)
	@STAGE="$$(mktemp -d)"; \
	cp -R $(APP) "$$STAGE/"; \
	ln -s /Applications "$$STAGE/Applications"; \
	hdiutil create -volname $(APP_NAME) -srcfolder "$$STAGE" -ov -format UDZO \
		"$(DIST)/$(APP_NAME)-darwin-$(ARCH).dmg" >/dev/null; \
	rm -rf "$$STAGE"; \
	ditto -c -k --keepParent $(APP) "$(DIST)/$(APP_NAME)-darwin-$(ARCH).zip"; \
	ls -lh $(DIST)

# Local release helper (dry-run by default; pass REAL=1 to build, sign, notarize, and tag).
release:
	@VERSION="$(if $(filter command line,$(origin VERSION)),$(VERSION),)" REAL="$(REAL)" \
		./$(APP_DIR)/scripts/release.sh \
		$(if $(filter command line,$(origin VERSION)),--version=$(VERSION),)

selftest:
	$(MAKE) --no-print-directory DEV=1 _selftest-run

_selftest-run:
	$(SWIFT)
	"$$($(SWIFT) --show-bin-path)/$(APP_NAME)" --selftest

i18n:
	@cd $(APP_DIR) && swift scripts/check-i18n.swift

entitlements:
	@./$(APP_DIR)/scripts/check-entitlements.sh

test: i18n entitlements selftest

# Render AppIcon.icns: generate all icon sizes via Swift into an .iconset, then pack with iconutil.
icon:
	$(MAKE) --no-print-directory DEV=1 _icon-run

_icon-run:
	$(SWIFT)
	rm -rf $(APP_DIR)/build/AppIcon.iconset
	"$$($(SWIFT) --show-bin-path)/$(APP_NAME)" --icon $(APP_DIR)/build/AppIcon.iconset
	iconutil -c icns $(APP_DIR)/build/AppIcon.iconset -o $(APP_DIR)/Resources/AppIcon.icns
	@echo "✓ Generated $(APP_DIR)/Resources/AppIcon.icns"

# Render Dark-mode documentation screenshots into docs/screenshots/ from live SwiftUI views.
screenshots:
	$(MAKE) --no-print-directory DEV=1 _screenshots-run

_screenshots-run:
	$(SWIFT)
	"$$($(SWIFT) --show-bin-path)/$(APP_NAME)" --screenshots docs/screenshots

# Export the persistent local signing keychain (for migrating machines or CI).
cert-export:
	@./$(APP_DIR)/scripts/export-cert.sh $(APP_DIR)/build/Kalo-Local-Signing.keychain-db

# Inspect the signing identity and designated requirement of the built app.
signing-info:
	@codesign -dvvv $(APP) 2>&1 | grep -E 'Identifier|Authority|TeamIdentifier|Signature|flags' || true
	@codesign -d -r- $(APP) 2>&1 | tail -n 1 || true

clean:
	rm -rf $(APP_DIR)/.build $(APP_DIR)/build
