import AppKit
import Combine
import SwiftUI
@preconcurrency import UserNotifications

/// Pure decision helper so reminder triggering rules are 100% unit-testable.
enum MeetingReminderPolicy {
    static func shouldTrigger(
        isAllDay: Bool,
        isDeclined: Bool,
        hasMeetingLink: Bool,
        startDate: Date,
        endDate: Date,
        now: Date,
        leadTimeSeconds: TimeInterval,
        onlyWithMeetingLink: Bool,
        alreadyNotified: Bool
    ) -> Bool {
        if alreadyNotified || isAllDay || isDeclined { return false }
        if onlyWithMeetingLink && !hasMeetingLink { return false }
        let remaining = startDate.timeIntervalSince(now)
        // Fire within [0, leadTimeSeconds] before start, or up to 60s past start if app just woke up
        return remaining <= leadTimeSeconds && remaining >= -60 && endDate > now
    }
}

@MainActor
final class MeetingReminderManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = MeetingReminderManager()

    private static let categoryID = "MEETING_REMINDER"
    private static let joinActionID = "JOIN_MEETING"

    private var notifiedEventIDs = Set<String>()
    private var snoozeTasks: [String: Task<Void, Never>] = [:]
    private var pendingNotificationURLs: [String: URL] = [:]
    private var alertPanel: NSPanel?
    private var autoDismissTask: Task<Void, Never>?
    private var notificationsConfigured = false

    private override init() {
        super.init()
    }

    func configureNotificationsIfAvailable() {
        guard !notificationsConfigured else { return }
        // UNUserNotificationCenter requires a real app bundle identifier
        guard Bundle.main.bundleIdentifier != nil else { return }
        notificationsConfigured = true

        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let joinAction = UNNotificationAction(
            identifier: Self.joinActionID,
            title: L.t("Join Meeting"),
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryID,
            actions: [joinAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func requestNotificationPermissionIfNeeded() {
        configureNotificationsIfAvailable()
        guard notificationsConfigured else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .sound]) { granted, error in
                    if let error {
                        Log.error("Notification permission error: \(error.localizedDescription)")
                    } else {
                        Log.info("Notification permission granted: \(granted)")
                    }
                }
            }
        }
    }

    /// Check today's loaded events and trigger any due reminders.
    func checkUpcomingEvents(now: Date = Date()) {
        let settings = Settings.shared
        guard settings.remindersEnabled else { return }

        let store = CalendarStore.shared
        let leadSeconds = TimeInterval(settings.reminderLeadMinutes.rawValue * 60)
        let todayEvents = store.events(on: now)

        for event in todayEvents {
            let due = MeetingReminderPolicy.shouldTrigger(
                isAllDay: event.isAllDay,
                isDeclined: event.isDeclined,
                hasMeetingLink: event.meetingLink != nil,
                startDate: event.startDate,
                endDate: event.endDate,
                now: now,
                leadTimeSeconds: leadSeconds,
                onlyWithMeetingLink: settings.remindOnlyWithMeetingLink,
                alreadyNotified: notifiedEventIDs.contains(event.id)
            )
            if due {
                notifiedEventIDs.insert(event.id)
                deliverReminder(for: event)
                break
            }
        }
    }

    /// Trigger a realistic preview reminder from Settings so users can test immediately.
    func sendPreviewReminder() {
        let now = Date()
        let sample = CalendarEventItem(
            id: "preview-\(Int(now.timeIntervalSince1970))",
            eventIdentifier: "preview",
            title: L.t("Weekly Product Sync"),
            startDate: now.addingTimeInterval(TimeInterval(Settings.shared.reminderLeadMinutes.rawValue * 60)),
            endDate: now.addingTimeInterval(TimeInterval((Settings.shared.reminderLeadMinutes.rawValue + 30) * 60)),
            isAllDay: false,
            calendarID: "preview",
            calendarTitle: L.t("Work"),
            calendarColor: .systemBlue,
            location: "https://meet.google.com/abc-defg-hij",
            notes: nil,
            url: URL(string: "https://meet.google.com/abc-defg-hij"),
            attendeeCount: 5,
            isDeclined: false,
            meetingLink: MeetingLink(provider: .googleMeet, url: URL(string: "https://meet.google.com/abc-defg-hij")!),
            isSample: true
        )
        deliverReminder(for: sample)
    }

    func deliverReminder(for event: CalendarEventItem) {
        let settings = Settings.shared
        Log.info("Triggering meeting reminder for '\(event.title)' (style=\(settings.reminderStyle.rawValue))")

        if settings.reminderSoundEnabled {
            NSSound(named: NSSound.Name("Glass"))?.play()
        }

        switch settings.reminderStyle {
        case .floatingCard:
            showFloatingCard(for: event)
        case .systemNotification:
            postSystemNotification(for: event)
        case .both:
            showFloatingCard(for: event)
            postSystemNotification(for: event)
        }
    }

    // MARK: - Floating Glass Alert Card

    private func showFloatingCard(for event: CalendarEventItem) {
        dismissFloatingCard()

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 126),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isMovableByWindowBackground = true
        panel.appearance = Settings.shared.appearance.nsAppearance

        let view = MeetingAlertCardView(
            event: event,
            settings: Settings.shared,
            onJoin: { [weak self] url in
                NSWorkspace.shared.open(url)
                self?.dismissFloatingCard()
            },
            onSnooze: { [weak self] in
                self?.dismissFloatingCard()
                self?.scheduleSnooze(for: event, minutes: 1)
            },
            onDismiss: { [weak self] in
                self?.dismissFloatingCard()
            }
        )

        let hosting = NSHostingView(rootView: view)
        let fit = hosting.fittingSize
        let size = NSSize(width: 324, height: max(118, fit.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting

        // Position at top-right of active screen (classic macOS alert slot, below menu bar)
        let screen = NSScreen.main ?? NSScreen.screens.first
        let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(
            x: vis.maxX - size.width - 16,
            y: vis.maxY - size.height - 14
        )
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = 1
        }

        alertPanel = panel

        // Auto-dismiss after 90 seconds if untouched so it never lingers forever
        autoDismissTask?.cancel()
        autoDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 90_000_000_000)
            guard !Task.isCancelled else { return }
            self?.dismissFloatingCard()
        }
    }

    func dismissFloatingCard() {
        autoDismissTask?.cancel()
        autoDismissTask = nil
        alertPanel?.orderOut(nil)
        alertPanel = nil
    }

    func applyAppearance(_ appearance: NSAppearance?) {
        alertPanel?.appearance = appearance
    }

    private func scheduleSnooze(for event: CalendarEventItem, minutes: Int) {
        snoozeTasks[event.id]?.cancel()
        snoozeTasks[event.id] = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(minutes * 60) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.snoozeTasks.removeValue(forKey: event.id)
            if event.endDate > Date() {
                self?.deliverReminder(for: event)
            }
        }
    }

    // MARK: - macOS System Notification

    private func postSystemNotification(for event: CalendarEventItem) {
        requestNotificationPermissionIfNeeded()
        guard notificationsConfigured else { return }

        let content = UNMutableNotificationContent()
        content.title = event.title

        let mins = max(0, Int(ceil(event.startDate.timeIntervalSinceNow / 60)))
        if mins <= 0 {
            content.subtitle = L.t("Starting now")
        } else {
            content.subtitle = L.f("Starts in %d min", mins)
        }

        var bodyParts: [String] = [event.calendarTitle]
        if let link = event.meetingLink {
            bodyParts.append(link.provider.displayName)
            content.categoryIdentifier = Self.categoryID
            pendingNotificationURLs[event.id] = link.url
        }
        content.body = bodyParts.joined(separator: " · ")
        if Settings.shared.reminderSoundEnabled {
            content.sound = .default
        }

        let request = UNNotificationRequest(identifier: event.id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                Log.error("Failed to post system notification: \(error.localizedDescription)")
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let id = response.notification.request.identifier
        await MainActor.run {
            if let url = self.pendingNotificationURLs[id] {
                NSWorkspace.shared.open(url)
            }
        }
    }
}

// MARK: - Floating Alert Card SwiftUI View

struct MeetingAlertCardView: View {
    let event: CalendarEventItem
    @ObservedObject var settings: Settings
    let onJoin: (URL) -> Void
    let onSnooze: () -> Void
    let onDismiss: () -> Void
    var fixedNow: Date? = nil

    @State private var now: Date
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(
        event: CalendarEventItem,
        settings: Settings,
        onJoin: @escaping (URL) -> Void,
        onSnooze: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        fixedNow: Date? = nil
    ) {
        self.event = event
        self.settings = settings
        self.onJoin = onJoin
        self.onSnooze = onSnooze
        self.onDismiss = onDismiss
        self.fixedNow = fixedNow
        _now = State(initialValue: fixedNow ?? Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Top bar: status badge + close button
            HStack(spacing: 6) {
                Circle()
                    .fill(Design.readableEventColor(event.calendarColor))
                    .frame(width: 8, height: 8)
                Text(countdownText)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isStartingOrLive ? Design.liveTextGreen : Color.accentColor)

                Text("·")
                    .foregroundStyle(.tertiary)

                Text(event.calendarTitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer()

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
                .withoutFocusRing()
            }

            // Title & time range
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Text(timeRange)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                    if event.attendeeCount > 0 {
                        Label(L.f("%d attendees", event.attendeeCount), systemImage: "person.2")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // Actions
            HStack(spacing: 8) {
                if let link = event.meetingLink {
                    Button {
                        onJoin(link.url)
                    } label: {
                        Label(L.t(link.provider.shortJoinTitleKey), systemImage: link.provider.symbolName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isStartingOrLive ? Color.white : Design.accentForeground)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(isStartingOrLive ? Design.liveActionGreen : Color.accentColor)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .withoutFocusRing()
                }

                Button(L.t("Snooze 1m")) {
                    onSnooze()
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .preferredColorScheme(settings.appearance.colorScheme)
        .onReceive(timer) { tick in
            if fixedNow == nil {
                now = tick
            }
        }
    }

    private var isStartingOrLive: Bool {
        event.startDate.timeIntervalSince(now) <= 15
    }

    private var countdownText: String {
        let diff = Int(ceil(event.startDate.timeIntervalSince(now)))
        if diff <= 0 {
            return L.t("Starting now")
        }
        let mins = diff / 60
        let secs = diff % 60
        if mins > 0 {
            return L.f("Starts in %d:%02d", mins, secs)
        }
        return L.f("Starts in %ds", secs)
    }

    private var timeRange: String {
        let f = DateFormatter()
        f.locale = settings.effectiveLocale
        f.dateFormat = settings.use24HourClock ? "HH:mm" : "h:mm a"
        return "\(f.string(from: event.startDate)) – \(f.string(from: event.endDate))"
    }
}
