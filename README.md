# Kalo

A clean, native macOS menu bar calendar, clock, and one-click meeting launcher.

Check your month, see today's schedule, track world clocks, and jump straight into your next video call — right from the menu bar, without opening a heavy calendar app.

> **macOS 14.0+** · **Free & Open Source** · **[Download Latest Release](https://github.com/godruoyi/Kalo/releases)**

<p align="center">
  <img src="docs/screenshots/popover-dark.png" alt="Kalo menu bar calendar and daily agenda in Dark Mode" width="460" />
</p>

---

## Features

### Calendar & World Clocks in One Click
Open a compact 6-row month view with optional week numbers, color-coded event dots synced directly from your macOS calendars (iCloud, Google, Exchange), today's agenda with one-click **Join** buttons, and live world clocks at the bottom.

### World Holidays & Lunar Calendar
Track public holidays and popular traditional festivals across 19 representative countries and regions — mix multiple regions at once (e.g. China, United States, Japan) with Primary/Secondary priority, automatic deduplication, a selected-day holiday strip, World Clock holiday indicators, and custom annual dates. Optional Chinese lunar dates, 24 solar terms, and automatically synced Mainland China adjusted workdays can be toggled independently in Settings.

<p align="center">
  <img src="docs/screenshots/settings-holidays-dark.png" alt="Kalo World Holidays settings in Dark Mode" width="680" />
</p>

### Never Miss a Call
Before a meeting starts, Kalo gently surfaces a floating card in the corner of your screen with a live countdown, one-click **Join**, and a **Snooze 1m** button.

<p align="center">
  <img src="docs/screenshots/meeting-alert-dark.png" alt="Kalo pre-meeting floating alert card in Dark Mode" width="460" />
</p>

### Customize Your Menu Bar
Keep it minimal with just the date and time, or add icons, week numbers, seconds, custom date formats, and a next-meeting countdown.

<p align="center">
  <img src="docs/screenshots/settings-menubar-dark.png" alt="Kalo Menu Bar customization settings in Dark Mode" width="680" />
</p>

### Flexible Calendars & Reminders
Filter calendars by account, fine-tune meeting reminders, and switch between **English / 简体中文** and **Light / Dark / System** appearance.

<p align="center">
  <img src="docs/screenshots/settings-calendar-dark.png" alt="Kalo Calendar and Meeting Reminders settings in Dark Mode" width="680" />
</p>

**Works with:** Google Meet · Zoom · Microsoft Teams · Webex · Feishu / Lark · Tencent Meeting / VooV · DingTalk · FaceTime · Whereby · Jitsi

---

## Install

1. Download the `.dmg` for your Mac from **[GitHub Releases](https://github.com/godruoyi/Kalo/releases)** (`arm64` for Apple Silicon, `amd64` for Intel).
2. Drag **Kalo.app** into **Applications** and open it.
3. Grant Calendar access when prompted.

---

Kalo reads your calendars locally through macOS EventKit — no accounts, no tracking. Mainland China holiday data is fetched from a public feed and cached locally. Want to build from source or contribute? See [AGENTS.md](AGENTS.md) and [docs/roadmap.md](docs/roadmap.md). Inspired by [Dato](https://sindresorhus.com/dato).
