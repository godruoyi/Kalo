# Roadmap & Backlog

## Backlog

### 1. In-App Auto-Update
- **Status**: Planned (public repository `https://github.com/godruoyi/Kalo` can host `latest.json` and archives via GitHub Releases).
- **Design**:
  - `Updater.swift` + `AutoUpdateScheduler.swift`: throttled update check (60s cooldown) when opening the menu bar popover, plus a manual check button under *Settings › General › About*.
  - Verification pipeline: stream architecture-matched `.zip` -> verify `SHA-256` -> extract -> verify signature (same Team ID Developer ID + Gatekeeper `spctl` + matching Bundle ID + anti-downgrade version check) -> atomic `.app` swap and relaunch with rollback on failure.

### 2. App Rebranding
- **Status**: Completed (renamed to **Kalo**, Bundle ID `com.godruoyi.kalo`, repository `https://github.com/godruoyi/Kalo`).
- **Scope**: App name, Bundle ID, local signing certificate name, build/release scripts, GitHub Actions workflows, and documentation.

### 3. One-Click Join + Meeting Recording & Live Translation (Meeting Companion)
- **Status**: Scoped (to start after core calendar and reminder UX are polished).
- **Core Concepts**:
  - **One-Click Entry**: Add a "Join & Start Live Captioning" action in the popover and pre-meeting alert card.
  - **Zero-Driver Dual-Track Audio Capture**: Use native macOS 14.2+ Core Audio Process Tap / ScreenCaptureKit to capture system output (remote participants) + local microphone (self) with no virtual audio driver or browser extension required, working across Google Meet, Zoom, Teams, and Feishu.
  - **Real-Time Transcription & Translation**: Streaming ASR with sentence segmentation + low-latency streaming translation, seeded with event title, attendees, and agenda as hotword context.
  - **Invisible Bilingual Caption HUD**: Always-on-top, draggable frosted-glass subtitle overlay with adjustable opacity and `sharingType = .none` so it stays hidden during screen sharing.
  - **Post-Meeting Export & Plugin Decoupling**: Export bilingual transcripts and AI summaries/action items; keep the calendar app decoupled via meeting lifecycle events so the companion module stays pluggable.
