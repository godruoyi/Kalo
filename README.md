# Kalo

A fast, native macOS menu bar calendar, world clock, Apple Reminders timeline, and one-click meeting launcher.

Check your month, see today's schedule and due tasks, track global holidays and world clocks, and jump straight into your next video call — right from the menu bar, without opening a heavy calendar app.

> **macOS 14.0+** · **Native SwiftUI & AppKit** · **Free & Open Source** · **[Download Latest Release](https://github.com/godruoyi/Kalo/releases)**

<p align="center">
  <img src="docs/screenshots/popover-dark.png" alt="Kalo menu bar calendar, multi-country holidays, daily agenda, and world clocks in Dark Mode" width="460" />
</p>

## Why Kalo?

- **Instant Calendar & One-Click Join** — 6-row month grid synced with iCloud, Google, Exchange, and CalDAV calendars, with direct **Join** buttons for 10+ meeting platforms.
- **Multi-Country World Holidays** — Mix public holidays and popular festivals across 19 countries/regions with native regional names, cross-country deduplication, custom annual dates, and optional Chinese lunar calendar & 24 solar terms.
- **Apple Reminders Built Right In** — View due and overdue reminders alongside your meetings in a merged timeline or separate section, and check tasks off inline.
- **Pre-Meeting Floating Alerts** — Gentle corner alert card with live countdown, one-click **Join**, and **Snooze 1m**.
- **World Clocks with Holiday Awareness** — Track live city times in the popover footer and see at a glance when a teammate's city is on a public holiday.
- **Private & Lightweight** — Reads Calendars and Reminders locally via macOS EventKit. No accounts, no cloud relay, no tracking.

---

## Features

### Multi-Country World Holidays & Lunar Calendar

Follow holidays across multiple countries at once (e.g. China, United States, Japan, United Kingdom) with clear **Primary** vs **Secondary** visual priority:

- **19 Representative Countries & Regions** — China (Mainland), Hong Kong, Taiwan, Japan, South Korea, Singapore, Thailand, Vietnam, United States, Canada, Mexico, Brazil, United Kingdom, Germany, France, Italy, Australia, India, and UAE.
- **Native Language Names by Default** — Each country's traditional holidays stay in their own recognizable script (`腊八`, `除夕`, `春节`, `雙十節`, `成人の日`, `MLK Day`, `Songkran`, `Seollal`) independent of app UI language, while shared global holidays follow your interface language (switchable anytime between **Native** and **App Language**).
- **Clean Overlap Handling** — Shared holidays automatically deduplicate (`🇨🇳🇺🇸🇯🇵 New Year's Day`), same-day collisions show a compact `+1` indicator in the month cell and expand cleanly in the selected-day holiday strip, and hovering reveals full details.
- **Custom Annual Dates & Lunar Calendar** — Add recurring Gregorian or Lunar anniversaries/company holidays, toggle Chinese lunar dates & 24 solar terms independently, and automatically sync Mainland China statutory adjusted workdays (`休` / `班`).

<p align="center">
  <img src="docs/screenshots/settings-holidays-dark.png" alt="Kalo World Holidays settings with multi-country priority and World Clocks suggestions" width="680" />
</p>

---

### Apple Reminders Integrated Into Your Schedule

Sync your Apple Reminders lists directly into the popover so meetings and tasks live in one unified daily view:

- Choose between a **Merged Timeline** (interleaved chronologically with your calendar events) or a **Separate Section**.
- Surface overdue tasks on Today, check reminders off inline with instant **Undo**, and spot days with incomplete tasks via hollow indicator rings on the month grid.

<p align="center">
  <img src="docs/screenshots/popover-reminders-dark.png" alt="Kalo popover showing Apple Reminders merged with daily meetings and hollow calendar rings" width="460" />
</p>

<p align="center">
  <img src="docs/screenshots/settings-reminders-dark.png" alt="Kalo Apple Reminders display and list settings in Dark Mode" width="680" />
</p>

---

### Never Miss a Call

Before an upcoming meeting starts, Kalo gently surfaces a floating card in the corner of your screen with a live countdown, one-click **Join**, and **Snooze 1m** (or use macOS system notifications, or both). Optionally restrict reminders to events that contain a meeting link.

<p align="center">
  <img src="docs/screenshots/meeting-alert-dark.png" alt="Kalo pre-meeting floating alert card in Dark Mode" width="460" />
</p>

**Works with:** Google Meet · Zoom · Microsoft Teams · Webex · Feishu / Lark · Tencent Meeting / VooV · DingTalk · FaceTime · Whereby · Jitsi

---

### World Clocks with City Holiday Awareness

Keep an eye on colleagues and clients across time zones right in the popover footer, complete with day/night icons, live UTC offsets (`Yesterday` / `Tomorrow`), and compact public holiday pills whenever a city is observing a holiday today.

<p align="center">
  <img src="docs/screenshots/settings-worldclocks-dark.png" alt="Kalo World Clocks settings in Dark Mode" width="680" />
</p>

---

### Customize Your Menu Bar & Calendar

Keep the menu bar minimal with just the date and time, or add dynamic date badges, week numbers, seconds, monospaced digits, custom date format strings, lunar/holiday summaries, and a next-meeting countdown. Filter calendars by account, switch between **English / 简体中文** and **Light / Dark / System** appearance, and stay up to date automatically via signed & notarized in-app updates.

<p align="center">
  <img src="docs/screenshots/settings-menubar-dark.png" alt="Kalo Menu Bar customization settings in Dark Mode" width="680" />
</p>

<p align="center">
  <img src="docs/screenshots/settings-calendar-dark.png" alt="Kalo Calendar and Meeting Reminders settings in Dark Mode" width="680" />
</p>

---

## Install

1. Download the signed & notarized `.dmg` for your Mac from **[GitHub Releases](https://github.com/godruoyi/Kalo/releases)** (`arm64` for Apple Silicon, `amd64` for Intel).
2. Drag **Kalo.app** into **Applications** and open it.
3. Grant **Calendar** (and optionally **Reminders**) access when prompted.

Once installed, Kalo checks GitHub Releases silently in the background and installs verified updates in-app with release notes.

---

## Privacy & Open Source

Kalo reads your calendars and reminders locally through macOS EventKit — no accounts, no analytics, no tracking. All global holiday rules run offline; only Mainland China adjusted workday announcements (`holiday-cn`) and optional app update checks make network requests.

Want to build from source or contribute? See [AGENTS.md](AGENTS.md) and [docs/roadmap.md](docs/roadmap.md). Inspired by [Dato](https://sindresorhus.com/dato).
