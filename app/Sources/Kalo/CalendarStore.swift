import AppKit
@preconcurrency import EventKit
import Foundation
import SwiftUI

struct CalendarSourceInfo: Identifiable, Equatable {
    let id: String
    let title: String
    let sourceTitle: String
    let color: NSColor
}

struct CalendarEventItem: Identifiable, Equatable {
    let id: String
    let eventIdentifier: String
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let calendarID: String
    let calendarTitle: String
    let calendarColor: NSColor
    let location: String?
    let notes: String?
    let url: URL?
    let attendeeCount: Int
    let isDeclined: Bool
    let meetingLink: MeetingLink?
    let isSample: Bool

    /// True for multi-day timed events spanning 23+ hours (including 23h DST spring-forward
    /// full-day blocks), such as cross-timezone Out-of-Office events stored as timed midnight-to-midnight
    /// ranges rather than `isAllDay`.
    var isMultiDaySpan: Bool {
        !isAllDay && endDate.timeIntervalSince(startDate) >= 23 * 3600
    }

    func isHappeningNow(at referenceDate: Date = Date()) -> Bool {
        !isAllDay && !isMultiDaySpan && startDate <= referenceDate && endDate > referenceDate
    }

    var isHappeningNow: Bool {
        isHappeningNow(at: Date())
    }

    var isPast: Bool {
        let now = Date()
        return !isAllDay && endDate <= now
    }
}

struct CalendarDayCell: Identifiable, Equatable {
    let date: Date
    let dayNumber: Int
    let isInCurrentMonth: Bool
    let isToday: Bool
    let isWeekend: Bool
    let lunarDate: LunarDate?
    let label: CalendarDayLabel?
    let extraHolidayCount: Int
    let badge: CalendarDayBadge?
    let tooltip: String?

    var id: TimeInterval { date.timeIntervalSince1970 }
}

struct CalendarWeekRow: Identifiable, Equatable {
    let weekNumber: Int
    let days: [CalendarDayCell]

    var id: String {
        "\(weekNumber)-\(days.first?.id ?? 0)"
    }
}

enum CalendarGridBuilder {
    static func buildMonth(
        for displayedMonth: Date,
        calendar: Calendar,
        today: Date = Date(),
        annotations: CalendarAnnotationOptions = .none
    ) -> [CalendarWeekRow] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth),
              let firstWeekInterval = calendar.dateInterval(of: .weekOfYear, for: monthInterval.start)
        else {
            return []
        }

        let startOfGrid = firstWeekInterval.start
        // Always build 6 rows (42 days) so the popover height never jumps between months
        var rows: [CalendarWeekRow] = []
        var cursor = startOfGrid

        var isoCal = calendar
        isoCal.firstWeekday = 2
        isoCal.minimumDaysInFirstWeek = 4

        for _ in 0..<6 {
            var weekDays: [CalendarDayCell] = []
            // Compute week number from the middle of the week (Thursday-aligned feel)
            let midWeekDate = calendar.date(byAdding: .day, value: 3, to: cursor) ?? cursor
            let weekNum = isoCal.component(.weekOfYear, from: midWeekDate)

            for _ in 0..<7 {
                let dayNumber = calendar.component(.day, from: cursor)
                let isInCurrentMonth = calendar.isDate(cursor, equalTo: displayedMonth, toGranularity: .month)
                let isToday = calendar.isDate(cursor, inSameDayAs: today)
                let weekday = calendar.component(.weekday, from: cursor)
                let isWeekend = (weekday == 1 || weekday == 7)
                let annotation = CalendarAnnotations.annotation(
                    for: cursor,
                    calendar: calendar,
                    options: annotations
                )

                weekDays.append(CalendarDayCell(
                    date: cursor,
                    dayNumber: dayNumber,
                    isInCurrentMonth: isInCurrentMonth,
                    isToday: isToday,
                    isWeekend: isWeekend,
                    lunarDate: annotation.lunar,
                    label: annotation.label,
                    extraHolidayCount: annotation.extraHolidayCount,
                    badge: annotation.badge,
                    tooltip: annotation.tooltip
                ))
                cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? cursor.addingTimeInterval(86400)
            }
            rows.append(CalendarWeekRow(weekNumber: weekNum, days: weekDays))
        }
        return rows
    }

    static func weekdaySymbols(calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        guard symbols.count == 7 else { return symbols }
        let startIndex = max(0, min(6, calendar.firstWeekday - 1))
        return Array(symbols[startIndex...]) + Array(symbols[..<startIndex])
    }
}

enum CalendarAuthState: Equatable {
    case authorized
    case notDetermined
    case denied
    case restricted

    var titleKey: String {
        switch self {
        case .authorized: return "Authorized"
        case .notDetermined: return "Not Determined"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        }
    }
}

private final class SendableEventStoreBox: @unchecked Sendable {
    let store: EKEventStore
    init(_ store: EKEventStore) { self.store = store }
}

@MainActor
final class CalendarStore: ObservableObject {
    static let shared = CalendarStore()

    private let eventStore = EKEventStore()
    var sharedEventStore: EKEventStore { eventStore }
    private let fetchQueue = DispatchQueue(label: "com.godruoyi.kalo.eventkit", qos: .userInitiated)
    private var fetchGeneration: Int = 0
    private var lastLoadedAt: Date?
    private var storeChangedObserver: NSObjectProtocol?

    @Published private(set) var authState: CalendarAuthState = .notDetermined
    @Published private(set) var calendars: [CalendarSourceInfo] = []
    @Published private(set) var monthEventsByDayKey: [String: [CalendarEventItem]] = [:]
    @Published private(set) var upNextEvent: CalendarEventItem?

    @Published var displayedMonth: Date = Date()
    @Published var selectedDate: Date = Calendar(identifier: .gregorian).startOfDay(for: Date())

    private var currentCalendar: Calendar { Settings.shared.effectiveCalendar }

    init() {
        refreshAuthorizationStatus()
        storeChangedObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: eventStore,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.reloadAll()
            }
        }
    }

    deinit {
        if let obs = storeChangedObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func refreshAuthorizationStatus() {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess, .authorized:
            authState = .authorized
        case .notDetermined:
            authState = .notDetermined
        case .denied, .writeOnly:
            authState = .denied
        case .restricted:
            authState = .restricted
        @unknown default:
            authState = .notDetermined
        }
    }

    func requestAccess() {
        Task {
            do {
                let granted = try await eventStore.requestFullAccessToEvents()
                Log.info("Calendar full access request result: \(granted)")
                refreshAuthorizationStatus()
                if granted {
                    Settings.shared.useSampleEvents = false
                    reloadAll()
                }
            } catch {
                Log.error("Calendar access request failed: \(error.localizedDescription)")
                refreshAuthorizationStatus()
            }
        }
    }

    func openCalendarPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func reloadIfStale(maxAge: TimeInterval) {
        if let last = lastLoadedAt, Date().timeIntervalSince(last) < maxAge {
            return
        }
        reloadAll()
    }

    func reloadAll() {
        refreshAuthorizationStatus()
        let settings = Settings.shared

        if settings.useSampleEvents {
            calendars = Self.sampleCalendars()
            loadSampleEvents(for: displayedMonth)
            lastLoadedAt = Date()
            return
        }

        guard authState == .authorized else {
            calendars = []
            monthEventsByDayKey = [:]
            upNextEvent = nil
            lastLoadedAt = Date()
            return
        }

        // Snapshot settings/state on MainActor, then run EventKit XPC queries off the main thread
        fetchGeneration += 1
        let gen = fetchGeneration
        let month = displayedMonth
        let cal = currentCalendar
        let showAllDay = settings.showAllDayEvents
        let showDeclined = settings.showDeclinedEvents
        let disabledIDs = settings.disabledCalendarIDs
        let activeGroup = settings.activeCalendarGroup
        let fallbackSourceTitle = L.t("Calendar")
        let storeBox = SendableEventStoreBox(self.eventStore)

        fetchQueue.async { [weak self] in
            let store = storeBox.store
            let ekCalendars = store.calendars(for: .event)
                .sorted { lhs, rhs in
                    if lhs.source.title != rhs.source.title {
                        return lhs.source.title.localizedCaseInsensitiveCompare(rhs.source.title) == .orderedAscending
                    }
                    return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
                }

            let calInfos = ekCalendars.map { ekCal in
                CalendarSourceInfo(
                    id: ekCal.calendarIdentifier,
                    title: ekCal.title,
                    sourceTitle: ekCal.source.title,
                    color: ekCal.color ?? .systemBlue
                )
            }

            let availableGroups = Set(calInfos.map { $0.sourceTitle.isEmpty ? fallbackSourceTitle : $0.sourceTitle })
            let effectiveActiveGroup = (activeGroup != nil && availableGroups.contains(activeGroup!)) ? activeGroup : nil

            let enabledEKCalendars = ekCalendars.filter { ekCal in
                guard !disabledIDs.contains(ekCal.calendarIdentifier) else { return false }
                if let group = effectiveActiveGroup, !group.isEmpty {
                    let src = ekCal.source.title.isEmpty ? fallbackSourceTitle : ekCal.source.title
                    return src == group
                }
                return true
            }

            let grouped = Self.fetchMonthEvents(
                store: store,
                month: month,
                calendar: cal,
                ekCalendars: enabledEKCalendars,
                showAllDay: showAllDay,
                showDeclined: showDeclined
            )
            let upNext = Self.fetchUpNextEvent(
                store: store,
                ekCalendars: enabledEKCalendars,
                showDeclined: showDeclined
            )

            Task { @MainActor in
                guard let self, self.fetchGeneration == gen else { return }
                if activeGroup != nil && effectiveActiveGroup == nil {
                    Settings.shared.activeCalendarGroup = nil
                }
                self.calendars = calInfos
                self.monthEventsByDayKey = grouped
                self.upNextEvent = upNext
                self.lastLoadedAt = Date()
            }
        }
    }

    func navigateMonth(by delta: Int) {
        if let next = currentCalendar.date(byAdding: .month, value: delta, to: displayedMonth) {
            displayedMonth = next
            reloadAll()
            ReminderStore.shared.reloadAll(for: next)
        }
    }

    func jumpToToday() {
        let now = Date()
        displayedMonth = now
        selectedDate = currentCalendar.startOfDay(for: now)
        reloadAll()
        ReminderStore.shared.reloadAll(for: now)
    }

    func selectDate(_ date: Date) {
        let dayStart = currentCalendar.startOfDay(for: date)
        selectedDate = dayStart
        if !currentCalendar.isDate(dayStart, equalTo: displayedMonth, toGranularity: .month) {
            displayedMonth = dayStart
            reloadAll()
            ReminderStore.shared.reloadAll(for: dayStart)
        }
    }

    func events(on date: Date) -> [CalendarEventItem] {
        monthEventsByDayKey[dayKey(for: date)] ?? []
    }

    func dotColors(on date: Date) -> [NSColor] {
        let items = events(on: date)
        var seenHex: Set<String> = []
        var colors: [NSColor] = []
        for item in items {
            let key = item.calendarID
            if !seenHex.contains(key) {
                seenHex.insert(key)
                colors.append(item.calendarColor)
                if colors.count >= 3 { break }
            }
        }
        return colors
    }

    func dayKey(for date: Date) -> String {
        Self.makeDayKey(for: date, calendar: currentCalendar)
    }

    private nonisolated static func makeDayKey(for date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    private nonisolated static func fetchMonthEvents(
        store: EKEventStore,
        month: Date,
        calendar cal: Calendar,
        ekCalendars: [EKCalendar],
        showAllDay: Bool,
        showDeclined: Bool
    ) -> [String: [CalendarEventItem]] {
        guard !ekCalendars.isEmpty else { return [:] }

        let rows = CalendarGridBuilder.buildMonth(for: month, calendar: cal)
        guard let firstDay = rows.first?.days.first?.date,
              let lastDay = rows.last?.days.last?.date,
              let rangeEnd = cal.date(byAdding: .day, value: 1, to: lastDay)
        else {
            return [:]
        }

        let predicate = store.predicateForEvents(withStart: firstDay, end: rangeEnd, calendars: ekCalendars)
        let ekEvents = store.events(matching: predicate)
        var grouped: [String: [CalendarEventItem]] = [:]

        for ev in ekEvents {
            if ev.isAllDay && !showAllDay { continue }
            let declined = isCurrentUserDeclined(ev)
            if declined && !showDeclined { continue }

            let item = makeItem(from: ev, isDeclined: declined)
            var cursor = max(cal.startOfDay(for: ev.startDate), firstDay)
            let effectiveEnd: Date
            if ev.isAllDay {
                effectiveEnd = cal.startOfDay(for: ev.endDate)
            } else {
                effectiveEnd = cal.startOfDay(for: ev.endDate.addingTimeInterval(-1))
            }
            let clampedEnd = min(max(cursor, effectiveEnd), lastDay)

            while cursor <= clampedEnd {
                let key = makeDayKey(for: cursor, calendar: cal)
                grouped[key, default: []].append(item)
                guard let nextDay = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = nextDay
            }
        }

        for (key, list) in grouped {
            grouped[key] = sortEvents(list)
        }
        return grouped
    }

    private nonisolated static func fetchUpNextEvent(
        store: EKEventStore,
        ekCalendars: [EKCalendar],
        showDeclined: Bool
    ) -> CalendarEventItem? {
        guard !ekCalendars.isEmpty else { return nil }
        let now = Date()
        let windowEnd = now.addingTimeInterval(2 * 3600)
        let predicate = store.predicateForEvents(
            withStart: now.addingTimeInterval(-12 * 3600),
            end: windowEnd,
            calendars: ekCalendars
        )
        let events = store.events(matching: predicate)

        let candidates: [CalendarEventItem] = events.compactMap { ev in
            if ev.isAllDay { return nil }
            if ev.endDate.timeIntervalSince(ev.startDate) >= 23 * 3600 { return nil }
            let declined = isCurrentUserDeclined(ev)
            if declined && !showDeclined { return nil }
            guard ev.endDate > now && ev.startDate <= windowEnd else { return nil }
            return makeItem(from: ev, isDeclined: declined)
        }
        return selectUpNextEvent(from: candidates, now: now)
    }

    nonisolated static func selectUpNextEvent(from events: [CalendarEventItem], now: Date) -> CalendarEventItem? {
        let current = events.filter { $0.isHappeningNow(at: now) }.max { lhs, rhs in
            if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
            return lhs.endDate > rhs.endDate
        }

        // Keep the join button available for the first five minutes of a meeting.
        if let current, now.timeIntervalSince(current.startDate) < 5 * 60 {
            return current
        }

        let upcoming = events.filter {
            !$0.isAllDay && !$0.isMultiDaySpan && $0.startDate > now
        }.min { lhs, rhs in
            if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
            return lhs.endDate < rhs.endDate
        }
        return upcoming ?? current
    }

    private nonisolated static func isCurrentUserDeclined(_ ev: EKEvent) -> Bool {
        guard let attendees = ev.attendees else { return false }
        return attendees.contains { $0.isCurrentUser && $0.participantStatus == .declined }
    }

    private nonisolated static func makeItem(from ev: EKEvent, isDeclined: Bool) -> CalendarEventItem {
        let link = MeetingLinkParser.extract(url: ev.url, location: ev.location, notes: ev.notes)
        let startTs = Int(ev.startDate.timeIntervalSince1970)
        return CalendarEventItem(
            id: "\(ev.eventIdentifier ?? UUID().uuidString)-\(startTs)",
            eventIdentifier: ev.eventIdentifier ?? "",
            title: ev.title?.isEmpty == false ? ev.title : "(No Title)",
            startDate: ev.startDate,
            endDate: ev.endDate,
            isAllDay: ev.isAllDay,
            calendarID: ev.calendar.calendarIdentifier,
            calendarTitle: ev.calendar.title,
            calendarColor: ev.calendar.color ?? .systemBlue,
            location: ev.location,
            notes: ev.notes,
            url: ev.url,
            attendeeCount: ev.attendees?.count ?? 0,
            isDeclined: isDeclined,
            meetingLink: link,
            isSample: false
        )
    }

    private nonisolated static func sortEvents(_ list: [CalendarEventItem]) -> [CalendarEventItem] {
        list.sorted { lhs, rhs in
            if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
            if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }

    func openEventInCalendarApp(_ event: CalendarEventItem) {
        let ts = event.startDate.timeIntervalSinceReferenceDate
        let script = """
        tell application "Calendar"
            activate
            view calendar at (date "\(formattedAppleScriptDate(event.startDate))")
        end tell
        """
        if let appleScript = NSAppleScript(source: script) {
            var err: NSDictionary?
            appleScript.executeAndReturnError(&err)
            if err == nil { return }
        }
        // Fallback: open Calendar.app directly
        _ = ts
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func formattedAppleScriptDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateStyle = .long
        f.timeStyle = .short
        return f.string(from: date)
    }

    // MARK: - Sample Events (optional demo mode)

    private static func sampleCalendars() -> [CalendarSourceInfo] {
        [
            CalendarSourceInfo(id: "sample-work", title: "Work", sourceTitle: "Sample", color: .systemBlue),
            CalendarSourceInfo(id: "sample-personal", title: "Personal", sourceTitle: "Sample", color: .systemGreen),
            CalendarSourceInfo(id: "sample-team", title: "Engineering", sourceTitle: "Sample", color: .systemOrange),
        ]
    }

    private func loadSampleEvents(for month: Date) {
        let cal = currentCalendar
        let now = Date()
        let today = cal.startOfDay(for: now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86400)
        let nextWeek = cal.date(byAdding: .day, value: 3, to: today) ?? today.addingTimeInterval(3 * 86400)

        let soonStart = now.addingTimeInterval(15 * 60)
        let soonEnd = soonStart.addingTimeInterval(30 * 60)

        func makeSample(
            id: String,
            title: String,
            start: Date,
            end: Date,
            allDay: Bool = false,
            calID: String,
            calTitle: String,
            color: NSColor,
            location: String? = nil,
            notes: String? = nil,
            attendees: Int = 0
        ) -> CalendarEventItem {
            CalendarEventItem(
                id: id,
                eventIdentifier: id,
                title: title,
                startDate: start,
                endDate: end,
                isAllDay: allDay,
                calendarID: calID,
                calendarTitle: calTitle,
                calendarColor: color,
                location: location,
                notes: notes,
                url: nil,
                attendeeCount: attendees,
                isDeclined: false,
                meetingLink: MeetingLinkParser.extract(url: nil, location: location, notes: notes),
                isSample: true
            )
        }

        let items: [CalendarEventItem] = [
            makeSample(
                id: "s-allday",
                title: "Q4 Sprint Planning Week",
                start: today,
                end: tomorrow,
                allDay: true,
                calID: "sample-team",
                calTitle: "Engineering",
                color: .systemOrange
            ),
            makeSample(
                id: "s-meet",
                title: "Daily Standup & Sync",
                start: soonStart,
                end: soonEnd,
                calID: "sample-work",
                calTitle: "Work",
                color: .systemBlue,
                location: "https://meet.google.com/abc-defg-hij",
                notes: "Agenda:\n1. Release readiness\n2. macOS menu bar polish\nJoin with Google Meet: https://meet.google.com/abc-defg-hij",
                attendees: 6
            ),
            makeSample(
                id: "s-zoom",
                title: "Design Critique",
                start: cal.date(byAdding: .hour, value: 16, to: today) ?? soonEnd,
                end: cal.date(byAdding: .hour, value: 17, to: today) ?? soonEnd.addingTimeInterval(3600),
                calID: "sample-work",
                calTitle: "Work",
                color: .systemBlue,
                location: "Zoom",
                notes: "Zoom link: https://us02web.zoom.us/j/89123456789",
                attendees: 4
            ),
            makeSample(
                id: "s-tomorrow",
                title: "1:1 Product Review",
                start: cal.date(byAdding: .hour, value: 10, to: tomorrow) ?? tomorrow,
                end: cal.date(byAdding: .hour, value: 11, to: tomorrow) ?? tomorrow,
                calID: "sample-work",
                calTitle: "Work",
                color: .systemBlue,
                location: "https://meet.google.com/xyz-uvwx-rst",
                notes: "Quarterly roadmap alignment.",
                attendees: 2
            ),
            makeSample(
                id: "s-personal",
                title: "Gym & Swim",
                start: cal.date(byAdding: .hour, value: 19, to: nextWeek) ?? nextWeek,
                end: cal.date(byAdding: .hour, value: 20, to: nextWeek) ?? nextWeek,
                calID: "sample-personal",
                calTitle: "Personal",
                color: .systemGreen,
                location: "City Sports Club"
            ),
        ]

        let settings = Settings.shared
        var grouped: [String: [CalendarEventItem]] = [:]
        for item in items {
            if item.isAllDay && !settings.showAllDayEvents { continue }
            if !settings.isCalendarVisible(id: item.calendarID, sourceTitle: "Sample") { continue }
            let key = dayKey(for: item.startDate)
            grouped[key, default: []].append(item)
        }
        for (k, v) in grouped {
            grouped[k] = Self.sortEvents(v)
        }
        monthEventsByDayKey = grouped
        upNextEvent = Self.selectUpNextEvent(from: items, now: now)
    }

    #if KALO_DEV
    /// Populates realistic in-memory demo calendars and events for automated README screenshot capture.
    func loadScreenshotDemoData(referenceDate now: Date) {
        let cal = currentCalendar
        let today = cal.startOfDay(for: now)
        displayedMonth = today
        selectedDate = today
        authState = .authorized

        calendars = [
            CalendarSourceInfo(id: "demo-work", title: "Work", sourceTitle: "Google", color: .systemBlue),
            CalendarSourceInfo(id: "demo-eng", title: "Engineering", sourceTitle: "Google", color: .systemOrange),
            CalendarSourceInfo(id: "demo-personal", title: "Personal", sourceTitle: "iCloud", color: .systemGreen),
            CalendarSourceInfo(id: "demo-design", title: "Design", sourceTitle: "iCloud", color: .systemPurple),
        ]

        func day(_ offset: Int, hour: Int, minute: Int = 0) -> Date {
            let base = cal.date(byAdding: .day, value: offset, to: today) ?? today
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? base
        }

        func makeEvent(
            id: String,
            title: String,
            start: Date,
            end: Date,
            allDay: Bool = false,
            calID: String,
            calTitle: String,
            color: NSColor,
            location: String? = nil,
            notes: String? = nil,
            url: URL? = nil,
            attendees: Int = 0
        ) -> CalendarEventItem {
            CalendarEventItem(
                id: id,
                eventIdentifier: id,
                title: title,
                startDate: start,
                endDate: end,
                isAllDay: allDay,
                calendarID: calID,
                calendarTitle: calTitle,
                calendarColor: color,
                location: location,
                notes: notes,
                url: url,
                attendeeCount: attendees,
                isDeclined: false,
                meetingLink: MeetingLinkParser.extract(url: url, location: location, notes: notes),
                isSample: false
            )
        }

        let items: [CalendarEventItem] = [
            makeEvent(
                id: "d-allday",
                title: "Q4 Sprint Planning Week",
                start: day(1, hour: 0),
                end: day(2, hour: 0),
                allDay: true,
                calID: "demo-eng",
                calTitle: "Engineering",
                color: .systemOrange
            ),
            makeEvent(
                id: "d-zoom",
                title: "Zoom Meeting",
                start: day(0, hour: 9, minute: 0),
                end: day(0, hour: 9, minute: 30),
                calID: "demo-work",
                calTitle: "Work",
                color: .systemBlue,
                location: "https://us02web.zoom.us/j/89123456789",
                attendees: 5
            ),
            makeEvent(
                id: "d-meet",
                title: "Google Meet",
                start: day(0, hour: 10, minute: 30),
                end: day(0, hour: 11, minute: 0),
                calID: "demo-eng",
                calTitle: "Engineering",
                color: .systemOrange,
                location: "https://meet.google.com/abc-defg-hij",
                attendees: 4
            ),
            makeEvent(
                id: "d-facebook",
                title: "Facebook",
                start: day(0, hour: 13, minute: 0),
                end: day(0, hour: 13, minute: 30),
                calID: "demo-personal",
                calTitle: "Personal",
                color: .systemGreen,
                location: "Facebook",
                url: URL(string: "https://www.facebook.com/rooms/1234567890"),
                attendees: 3
            ),
            makeEvent(
                id: "d-tencent",
                title: "腾讯会议",
                start: day(0, hour: 15, minute: 0),
                end: day(0, hour: 15, minute: 30),
                calID: "demo-design",
                calTitle: "Design",
                color: .systemPurple,
                location: "https://meeting.tencent.com/dm/AbCdEf123456",
                attendees: 6
            ),
            makeEvent(
                id: "d-feishu",
                title: "飞书会议",
                start: day(0, hour: 16, minute: 30),
                end: day(0, hour: 17, minute: 0),
                calID: "demo-work",
                calTitle: "Work",
                color: .systemBlue,
                location: "https://vc.feishu.cn/j/123456789",
                attendees: 8
            ),
            makeEvent(
                id: "d-prev1",
                title: "Architecture Review",
                start: day(-4, hour: 11),
                end: day(-4, hour: 12),
                calID: "demo-eng",
                calTitle: "Engineering",
                color: .systemOrange
            ),
            makeEvent(
                id: "d-prev2",
                title: "Team Lunch",
                start: day(-2, hour: 12),
                end: day(-2, hour: 13),
                calID: "demo-personal",
                calTitle: "Personal",
                color: .systemGreen
            ),
            makeEvent(
                id: "d-prev3",
                title: "Product Sync",
                start: day(-1, hour: 15),
                end: day(-1, hour: 16),
                calID: "demo-work",
                calTitle: "Work",
                color: .systemBlue
            ),
            makeEvent(
                id: "d-next1",
                title: "1:1 Product Review",
                start: day(1, hour: 10),
                end: day(1, hour: 11),
                calID: "demo-work",
                calTitle: "Work",
                color: .systemBlue,
                location: "https://meet.google.com/xyz-uvwx-rst",
                attendees: 2
            ),
            makeEvent(
                id: "d-next2",
                title: "Gym & Swim",
                start: day(2, hour: 19),
                end: day(2, hour: 20),
                calID: "demo-personal",
                calTitle: "Personal",
                color: .systemGreen
            ),
            makeEvent(
                id: "d-next3",
                title: "Release Retrospective",
                start: day(4, hour: 14),
                end: day(4, hour: 15),
                calID: "demo-eng",
                calTitle: "Engineering",
                color: .systemOrange
            ),
            makeEvent(
                id: "d-next4",
                title: "UI Polish Session",
                start: day(4, hour: 16),
                end: day(4, hour: 17),
                calID: "demo-design",
                calTitle: "Design",
                color: .systemPurple
            ),
        ]

        var grouped: [String: [CalendarEventItem]] = [:]
        for item in items {
            let key = dayKey(for: item.startDate)
            grouped[key, default: []].append(item)
        }
        for (k, v) in grouped {
            grouped[k] = Self.sortEvents(v)
        }
        monthEventsByDayKey = grouped
        upNextEvent = nil
    }
    #endif
}
