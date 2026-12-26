#!/bin/bash
# Release builds enable Hardened Runtime: every protected capability declared via a usage
# description in Info.plist must also have its corresponding entitlement enabled, otherwise
# the capability fails silently in signed release builds. Executed by `make test` and CI.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PLIST="$APP_DIR/Resources/Info.plist"
ENT="$APP_DIR/Resources/Kalo.entitlements"

plutil -lint "$PLIST" >/dev/null
plutil -lint "$ENT" >/dev/null

has_plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$PLIST" >/dev/null 2>&1; }
ent_true() { [ "$(/usr/libexec/PlistBuddy -c "Print :$1" "$ENT" 2>/dev/null)" = "true" ]; }

fail=0
while read -r usage ent; do
  if has_plist "$usage"; then
    if ent_true "$ent"; then
      echo "   ✓ ${usage} → ${ent}"
    else
      echo "✗ Info.plist declares ${usage}, but Kalo.entitlements is missing ${ent} = true" >&2
      fail=1
    fi
  fi
done <<'MAP'
NSMicrophoneUsageDescription com.apple.security.device.audio-input
NSCameraUsageDescription com.apple.security.device.camera
NSAppleEventsUsageDescription com.apple.security.automation.apple-events
NSContactsUsageDescription com.apple.security.personal-information.addressbook
NSCalendarsUsageDescription com.apple.security.personal-information.calendars
NSCalendarsFullAccessUsageDescription com.apple.security.personal-information.calendars
NSRemindersUsageDescription com.apple.security.personal-information.reminders
NSRemindersFullAccessUsageDescription com.apple.security.personal-information.reminders
NSLocationUsageDescription com.apple.security.personal-information.location
MAP

[ "$fail" = 0 ] && echo "✓ entitlements match Info.plist"
exit "$fail"
