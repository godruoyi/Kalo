import AppKit
@preconcurrency import EventKit
import Foundation
import SwiftUI

struct ReminderListInfo: Identifiable, Equatable {
    let id: String
    let title: String
    let sourceTitle: String
    let color: NSColor
}

enum ReminderPriority: Int, Equatable, Comparable {
    case none = 0
    case low = 1
    case medium = 2
    case high = 3

    static func < (lhs: ReminderPriority, rhs: ReminderPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Maps Apple EventKit's RFC 5545 priority values (0 none, 1..4 high, 5 medium, 6..9 low).
    static func fromEventKit(_ raw: Int) -> ReminderPriority {
        switch raw {
        case 1...4: return .high
        case 5: return .medium
        case 6...9: return .low
        default: return .none
        }
    }

    var badgeText: String? {
        switch self {
        case .none: return nil
        case .low: return "!"
        case .medium: return "!!"
        case .high: return "!!!"
        }
    }
}

struct ReminderItem: Identifiable, Equatable {
    let id: String
    let externalIdentifier: String?
    let title: String
    let notes: String?
    let url: URL?
    let dueDate: Date?
    let hasDueTime: Bool
    let isCompleted: Bool
    let completionDate: Date?
    let priority: ReminderPriority
    let listID: String
    let listTitle: String
    let listColor: NSColor
    let sourceTitle: String
    let isSample: Bool
}

struct CalendarDayIndicator: Equatable {
    enum Kind: Equatable {
        case event
        case reminder
    }

    let color: NSColor
    let kind: Kind
}

enum DayAgendaEntry: Identifiable, Equatable {
    case event(CalendarEventItem)
    case reminder(ReminderItem)

    var id: String {
        switch self {
        case .event(let item): return "ev-\(item.id)"
        case .reminder(let item): return "rem-\(item.id)"
        }
    }
}

/// Pure sorting, overdue detection, timeline merging, and indicator composition helpers.
enum ReminderOrganizer {
    /// True when an incomplete reminder was due on a calendar day strictly before `today`.
    static func isPastDueDay(_ item: ReminderItem, today: Date, calendar: Calendar) -> Bool {
        guard !item.isCompleted, let due = item.dueDate else { return false }
        let startOfToday = calendar.startOfDay(for: today)
        return calendar.startOfDay(for: due) < startOfToday
    }

    /// True when an incomplete reminder is past its due day, or past its due time earlier today.
    static func isOverdue(_ item: ReminderItem, now: Date, calendar: Calendar) -> Bool {
        guard !item.isCompleted, let due = item.dueDate else { return false }
        if isPastDueDay(item, today: now, calendar: calendar) {
            return true
        }
        return item.hasDueTime && due < now
    }

    static func sortReminders(_ list: [ReminderItem], calendar: Calendar, today: Date) -> [ReminderItem] {
        let startOfToday = calendar.startOfDay(for: today)
        return list.sorted { lhs, rhs in
            if lhs.isCompleted != rhs.isCompleted {
                return !lhs.isCompleted
            }

            let lhsPast = !lhs.isCompleted && (lhs.dueDate.map { calendar.startOfDay(for: $0) < startOfToday } ?? false)
            let rhsPast = !rhs.isCompleted && (rhs.dueDate.map { calendar.startOfDay(for: $0) < startOfToday } ?? false)
            if lhsPast != rhsPast {
                return lhsPast
            }

            switch (lhs.dueDate, rhs.dueDate) {
            case let (lDue?, rDue?):
                let lDay = calendar.startOfDay(for: lDue)
                let rDay = calendar.startOfDay(for: rDue)
                if lDay != rDay {
                    return lDay < rDay
                }
                if lhs.hasDueTime != rhs.hasDueTime {
                    return !lhs.hasDueTime
                }
                if lhs.hasDueTime && lDue != rDue {
                    return lDue < rDue
                }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }

            if lhs.priority != rhs.priority {
                return lhs.priority > rhs.priority
            }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }

    static func remindersForDate(
        _ date: Date,
        monthByDayKey: [String: [ReminderItem]],
        overdue: [ReminderItem],
        showOverdueOnToday: Bool,
        dayKey: String,
        calendar: Calendar,
        today: Date
    ) -> [ReminderItem] {
        let scheduled = monthByDayKey[dayKey] ?? []
        guard showOverdueOnToday && calendar.isDate(date, inSameDayAs: today) && !overdue.isEmpty else {
            return scheduled
        }

        var seen = Set<String>()
        var combined: [ReminderItem] = []
        for item in overdue where seen.insert(item.id).inserted {
            combined.append(item)
        }
        for item in scheduled where seen.insert(item.id).inserted {
            combined.append(item)
        }
        return sortReminders(combined, calendar: calendar, today: today)
    }

    /// Combines events and reminders into a single chronological agenda:
    /// 1. All-day events, overdue reminders, and all-day reminders at the top
    /// 2. Timed events and timed reminders interleaved chronologically
    /// 3. Completed all-day/overdue reminders at the bottom
    static func mergeTimeline(
        events: [CalendarEventItem],
        reminders: [ReminderItem],
        calendar: Calendar,
        today: Date
    ) -> [DayAgendaEntry] {
        let allDayEvents = events.filter { $0.isAllDay }
        let timedEvents = events.filter { !$0.isAllDay }

        let topReminders = reminders.filter { rem in
            !rem.isCompleted && (!rem.hasDueTime || isPastDueDay(rem, today: today, calendar: calendar))
        }
        let timedReminders = reminders.filter { rem in
            !rem.isCompleted && rem.hasDueTime && !isPastDueDay(rem, today: today, calendar: calendar)
        }
        let completedReminders = reminders.filter { $0.isCompleted }

        var result: [DayAgendaEntry] = []
        result.append(contentsOf: allDayEvents.map { .event($0) })
        result.append(contentsOf: topReminders.map { .reminder($0) })

        var timed: [(date: Date, isReminder: Bool, title: String, entry: DayAgendaEntry)] = []
        for ev in timedEvents {
            timed.append((ev.startDate, false, ev.title, .event(ev)))
        }
        for rem in timedReminders {
            timed.append((rem.dueDate ?? today, true, rem.title, .reminder(rem)))
        }
        timed.sort { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            if lhs.isReminder != rhs.isReminder { return !lhs.isReminder }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
        result.append(contentsOf: timed.map { $0.entry })
        result.append(contentsOf: completedReminders.map { .reminder($0) })
        return result
    }

    /// Composes up to `limit` calendar-cell indicators, reserving at least one slot for reminders
    /// when both events and reminders exist on the same day.
    static func composeDayIndicators(
        eventColors: [NSColor],
        reminderColors: [NSColor],
        limit: Int = 3
    ) -> [CalendarDayIndicator] {
        guard limit > 0 else { return [] }
        if reminderColors.isEmpty {
            return eventColors.prefix(limit).map { CalendarDayIndicator(color: $0, kind: .event) }
        }
        if eventColors.isEmpty {
            return reminderColors.prefix(limit).map { CalendarDayIndicator(color: $0, kind: .reminder) }
        }

        let maxEvents = max(1, limit - 1)
        let takenEvents = Array(eventColors.prefix(maxEvents))
        let remaining = max(0, limit - takenEvents.count)
        let takenReminders = Array(reminderColors.prefix(remaining))

        return takenEvents.map { CalendarDayIndicator(color: $0, kind: .event) }
            + takenReminders.map { CalendarDayIndicator(color: $0, kind: .reminder) }
    }
}

private final class SendableReminderStoreBox: @unchecked Sendable {
    let store: EKEventStore
    init(_ store: EKEventStore) { self.store = store }
}

@MainActor
final class ReminderStore: ObservableObject {
    static let shared = ReminderStore()

    private let eventStore: EKEventStore
    private let fetchQueue = DispatchQueue(label: "com.godruoyi.kalo.reminders", qos: .userInitiated)
    private var fetchGeneration: Int = 0
    private var lastLoadedAt: Date?
    private var storeChangedObserver: NSObjectProtocol?
    private var pendingCommitTasks: [String: Task<Void, Never>] = [:]
    private var sampleItems: [ReminderItem] = []

    @Published private(set) var authState: CalendarAuthState = .notDetermined
    @Published private(set) var lists: [ReminderListInfo] = []
    @Published private(set) var monthRemindersByDayKey: [String: [ReminderItem]] = [:]
    @Published private(set) var overdueReminders: [ReminderItem] = []
    @Published private(set) var undatedReminders: [ReminderItem] = []
    /// Reminders visually checked off while waiting for the 1.5s undo window before hiding/committing.
    @Published private(set) var pendingCompletionIDs: Set<String> = []

    private var currentCalendar: Calendar { Settings.shared.effectiveCalendar }

    init(eventStore: EKEventStore? = nil) {
        self.eventStore = eventStore ?? CalendarStore.shared.sharedEventStore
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
        let status = EKEventStore.authorizationStatus(for: .reminder)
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
                let granted = try await eventStore.requestFullAccessToReminders()
                Log.info("Reminders full access request result: \(granted)")
                refreshAuthorizationStatus()
                if granted {
                    Settings.shared.showRemindersInPopover = true
                    reloadAll()
                }
            } catch {
                Log.error("Reminders access request failed: \(error.localizedDescription)")
                refreshAuthorizationStatus()
            }
        }
    }

    func openRemindersPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
            NSWorkspace.shared.open(url)
        }
    }

    func openRemindersApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func openReminderInRemindersApp(_ item: ReminderItem) {
        if let extID = item.externalIdentifier, !extID.isEmpty,
           let url = URL(string: "x-apple-reminderkit://REMCDReminder/\(extID)"),
           NSWorkspace.shared.open(url)
        {
            return
        }
        openRemindersApp()
    }

    func reloadIfStale(maxAge: TimeInterval) {
        if let last = lastLoadedAt, Date().timeIntervalSince(last) < maxAge {
            return
        }
        reloadAll()
    }

    func reloadAll(for monthOverride: Date? = nil) {
        refreshAuthorizationStatus()
        let settings = Settings.shared
        let month = monthOverride ?? CalendarStore.shared.displayedMonth

        if settings.useSampleEvents {
            lists = Self.sampleLists()
            if sampleItems.isEmpty {
                sampleItems = Self.buildSampleReminders(calendar: currentCalendar, now: Date())
            }
            applySampleReminders(for: month)
            lastLoadedAt = Date()
            return
        }

        guard authState == .authorized else {
            lists = []
            monthRemindersByDayKey = [:]
            overdueReminders = []
            undatedReminders = []
            lastLoadedAt = Date()
            return
        }

        fetchGeneration += 1
        let gen = fetchGeneration
        let cal = currentCalendar
        let showCompleted = settings.showCompletedReminders
        let disabledIDs = settings.disabledReminderListIDs
        let storeBox = SendableReminderStoreBox(self.eventStore)
        let now = Date()

        fetchQueue.async { [weak self] in
            let store = storeBox.store
            let ekLists = store.calendars(for: .reminder)
                .sorted { lhs, rhs in
                    if lhs.source.title != rhs.source.title {
                        return lhs.source.title.localizedCaseInsensitiveCompare(rhs.source.title) == .orderedAscending
                    }
                    return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
                }

            let listInfos = ekLists.map { ekCal in
                ReminderListInfo(
                    id: ekCal.calendarIdentifier,
                    title: ekCal.title,
                    sourceTitle: ekCal.source.title,
                    color: ekCal.color ?? .systemOrange
                )
            }

            let enabledLists = ekLists.filter { !disabledIDs.contains($0.calendarIdentifier) }
            guard !enabledLists.isEmpty else {
                Task { @MainActor in
                    guard let self, self.fetchGeneration == gen else { return }
                    self.lists = listInfos
                    self.monthRemindersByDayKey = [:]
                    self.overdueReminders = []
                    self.undatedReminders = []
                    self.lastLoadedAt = Date()
                }
                return
            }

            let rows = CalendarGridBuilder.buildMonth(for: month, calendar: cal)
            guard let firstDay = rows.first?.days.first?.date,
                  let lastDay = rows.last?.days.last?.date,
                  let rangeEnd = cal.date(byAdding: .day, value: 1, to: lastDay)
            else {
                return
            }

            let incompletePredicate = store.predicateForIncompleteReminders(
                withDueDateStarting: nil,
                ending: nil,
                calendars: enabledLists
            )

            let group = DispatchGroup()
            var incompleteEK: [EKReminder] = []
            var completedEK: [EKReminder] = []

            group.enter()
            store.fetchReminders(matching: incompletePredicate) { fetched in
                incompleteEK = fetched ?? []
                group.leave()
            }

            if showCompleted {
                let completedPredicate = store.predicateForCompletedReminders(
                    withCompletionDateStarting: firstDay,
                    ending: rangeEnd,
                    calendars: enabledLists
                )
                group.enter()
                store.fetchReminders(matching: completedPredicate) { fetched in
                    completedEK = fetched ?? []
                    group.leave()
                }
            }

            group.notify(queue: .global(qos: .userInitiated)) {
                var allByID: [String: ReminderItem] = [:]
                for ek in incompleteEK {
                    let item = Self.makeItem(from: ek, calendar: cal)
                    allByID[item.id] = item
                }
                for ek in completedEK {
                    let item = Self.makeItem(from: ek, calendar: cal)
                    allByID[item.id] = item
                }

                let bucketed = Self.bucketReminders(
                    Array(allByID.values),
                    firstDay: firstDay,
                    lastDay: lastDay,
                    now: now,
                    calendar: cal
                )

                Task { @MainActor in
                    guard let self, self.fetchGeneration == gen else { return }
                    self.lists = listInfos
                    self.monthRemindersByDayKey = bucketed.byDayKey
                    self.overdueReminders = bucketed.overdue
                    self.undatedReminders = bucketed.undated
                    self.lastLoadedAt = Date()
                }
            }
        }
    }

    func reminders(on date: Date, today: Date = Date()) -> [ReminderItem] {
        ReminderOrganizer.remindersForDate(
            date,
            monthByDayKey: monthRemindersByDayKey,
            overdue: overdueReminders,
            showOverdueOnToday: Settings.shared.showOverdueRemindersOnToday,
            dayKey: Self.makeDayKey(for: date, calendar: currentCalendar),
            calendar: currentCalendar,
            today: today
        )
    }

    func indicatorColors(on date: Date) -> [NSColor] {
        let key = Self.makeDayKey(for: date, calendar: currentCalendar)
        let items = monthRemindersByDayKey[key] ?? []
        var seen: Set<String> = []
        var colors: [NSColor] = []
        for item in items where !item.isCompleted && !pendingCompletionIDs.contains(item.id) {
            if seen.insert(item.listID).inserted {
                colors.append(item.listColor)
                if colors.count >= 3 { break }
            }
        }
        return colors
    }

    func isVisuallyCompleted(_ item: ReminderItem) -> Bool {
        item.isCompleted || pendingCompletionIDs.contains(item.id)
    }

    /// Toggles completion state. When hiding completed items, holds a 1.5s undo window before committing.
    func toggleCompletion(_ item: ReminderItem) {
        // Clicking again during the undo window cancels completion immediately.
        if let existingTask = pendingCommitTasks.removeValue(forKey: item.id) {
            existingTask.cancel()
            pendingCompletionIDs.remove(item.id)
            return
        }

        let targetCompleted = !item.isCompleted
        let shouldDelayHide = targetCompleted && !Settings.shared.showCompletedReminders

        if shouldDelayHide {
            pendingCompletionIDs.insert(item.id)
            pendingCommitTasks[item.id] = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self else { return }
                    self.pendingCommitTasks.removeValue(forKey: item.id)
                    self.commitCompletion(item, completed: true)
                }
            }
        } else {
            commitCompletion(item, completed: targetCompleted)
        }
    }

    /// Immediately persists any in-flight undo-window completions (e.g. when popover closes or app quits).
    func flushPendingCompletions() {
        let pendingIDs = Array(pendingCommitTasks.keys)
        guard !pendingIDs.isEmpty else { return }

        for id in pendingIDs {
            pendingCommitTasks.removeValue(forKey: id)?.cancel()
            if let item = findCachedItem(id: id) {
                commitCompletion(item, completed: true)
            } else {
                pendingCompletionIDs.remove(id)
            }
        }
    }

    private func findCachedItem(id: String) -> ReminderItem? {
        if let found = overdueReminders.first(where: { $0.id == id }) { return found }
        if let found = undatedReminders.first(where: { $0.id == id }) { return found }
        for list in monthRemindersByDayKey.values {
            if let found = list.first(where: { $0.id == id }) { return found }
        }
        return nil
    }

    private func commitCompletion(_ item: ReminderItem, completed: Bool) {
        pendingCompletionIDs.remove(item.id)

        if item.isSample || Settings.shared.useSampleEvents {
            if let idx = sampleItems.firstIndex(where: { $0.id == item.id }) {
                let old = sampleItems[idx]
                sampleItems[idx] = ReminderItem(
                    id: old.id,
                    externalIdentifier: old.externalIdentifier,
                    title: old.title,
                    notes: old.notes,
                    url: old.url,
                    dueDate: old.dueDate,
                    hasDueTime: old.hasDueTime,
                    isCompleted: completed,
                    completionDate: completed ? Date() : nil,
                    priority: old.priority,
                    listID: old.listID,
                    listTitle: old.listTitle,
                    listColor: old.listColor,
                    sourceTitle: old.sourceTitle,
                    isSample: true
                )
                applySampleReminders(for: CalendarStore.shared.displayedMonth)
            }
            return
        }

        let itemID = item.id
        let storeBox = SendableReminderStoreBox(self.eventStore)
        fetchQueue.async { [weak self] in
            let store = storeBox.store
            guard let ekReminder = store.calendarItem(withIdentifier: itemID) as? EKReminder else {
                Task { @MainActor in self?.reloadAll() }
                return
            }
            ekReminder.isCompleted = completed
            ekReminder.completionDate = completed ? Date() : nil
            do {
                try store.save(ekReminder, commit: true)
            } catch {
                Log.error("Failed to save reminder completion: \(error.localizedDescription)")
            }
            Task { @MainActor in
                self?.reloadAll()
            }
        }
    }

    // MARK: - Bucketing & Conversion

    private nonisolated static func makeDayKey(for date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    private nonisolated static func makeItem(from ek: EKReminder, calendar: Calendar) -> ReminderItem {
        let dueComponents = ek.dueDateComponents
        let hasTime = dueComponents?.hour != nil
        let dueDate: Date? = dueComponents.flatMap { comps in
            let resolveCal = comps.calendar ?? calendar
            return resolveCal.date(from: comps)
        }
        let title = ek.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        return ReminderItem(
            id: ek.calendarItemIdentifier,
            externalIdentifier: ek.calendarItemExternalIdentifier,
            title: (title?.isEmpty == false ? title! : "(No Title)"),
            notes: ek.notes,
            url: ek.url,
            dueDate: dueDate,
            hasDueTime: hasTime,
            isCompleted: ek.isCompleted,
            completionDate: ek.completionDate,
            priority: ReminderPriority.fromEventKit(ek.priority),
            listID: ek.calendar.calendarIdentifier,
            listTitle: ek.calendar.title,
            listColor: ek.calendar.color ?? .systemOrange,
            sourceTitle: ek.calendar.source.title,
            isSample: false
        )
    }

    private nonisolated static func bucketReminders(
        _ items: [ReminderItem],
        firstDay: Date,
        lastDay: Date,
        now: Date,
        calendar: Calendar
    ) -> (byDayKey: [String: [ReminderItem]], overdue: [ReminderItem], undated: [ReminderItem]) {
        var byDay: [String: [ReminderItem]] = [:]
        var overdue: [ReminderItem] = []
        var undated: [ReminderItem] = []

        for item in items {
            if let due = item.dueDate {
                let dueDay = calendar.startOfDay(for: due)
                if ReminderOrganizer.isPastDueDay(item, today: now, calendar: calendar) {
                    overdue.append(item)
                }
                if dueDay >= firstDay && dueDay <= lastDay {
                    let key = makeDayKey(for: dueDay, calendar: calendar)
                    byDay[key, default: []].append(item)
                }
            } else if item.isCompleted, let completedAt = item.completionDate {
                let compDay = calendar.startOfDay(for: completedAt)
                if compDay >= firstDay && compDay <= lastDay {
                    let key = makeDayKey(for: compDay, calendar: calendar)
                    byDay[key, default: []].append(item)
                }
            } else {
                undated.append(item)
            }
        }

        for (key, list) in byDay {
            byDay[key] = ReminderOrganizer.sortReminders(list, calendar: calendar, today: now)
        }
        overdue = ReminderOrganizer.sortReminders(overdue, calendar: calendar, today: now)
        undated = ReminderOrganizer.sortReminders(undated, calendar: calendar, today: now)
        return (byDay, overdue, undated)
    }

    // MARK: - Sample / Demo Mode Data

    private static func sampleLists() -> [ReminderListInfo] {
        [
            ReminderListInfo(id: "sample-rem-work", title: "Work Tasks", sourceTitle: "Sample", color: .systemOrange),
            ReminderListInfo(id: "sample-rem-personal", title: "Personal", sourceTitle: "Sample", color: .systemBlue),
            ReminderListInfo(id: "sample-rem-inbox", title: "Inbox", sourceTitle: "Sample", color: .systemPurple),
        ]
    }

    private static func buildSampleReminders(calendar cal: Calendar, now: Date) -> [ReminderItem] {
        let today = cal.startOfDay(for: now)
        let yesterday = cal.date(byAdding: .day, value: -1, to: today) ?? today.addingTimeInterval(-86400)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86400)
        let todayAfternoon = cal.date(bySettingHour: 15, minute: 30, second: 0, of: today) ?? today

        return [
            ReminderItem(
                id: "s-rem-overdue",
                externalIdentifier: nil,
                title: "Send Q4 roadmap recap",
                notes: "Share finalized milestones with engineering and design leads.",
                url: nil,
                dueDate: yesterday,
                hasDueTime: false,
                isCompleted: false,
                completionDate: nil,
                priority: .high,
                listID: "sample-rem-work",
                listTitle: "Work Tasks",
                listColor: .systemOrange,
                sourceTitle: "Sample",
                isSample: true
            ),
            ReminderItem(
                id: "s-rem-today-timed",
                externalIdentifier: nil,
                title: "Review PR #142 before release cut",
                notes: "Double-check entitlements and dark-mode contrast.",
                url: URL(string: "https://github.com/godruoyi/Kalo"),
                dueDate: todayAfternoon,
                hasDueTime: true,
                isCompleted: false,
                completionDate: nil,
                priority: .medium,
                listID: "sample-rem-work",
                listTitle: "Work Tasks",
                listColor: .systemOrange,
                sourceTitle: "Sample",
                isSample: true
            ),
            ReminderItem(
                id: "s-rem-today-allday",
                externalIdentifier: nil,
                title: "Pick up coffee beans",
                notes: nil,
                url: nil,
                dueDate: today,
                hasDueTime: false,
                isCompleted: false,
                completionDate: nil,
                priority: .none,
                listID: "sample-rem-personal",
                listTitle: "Personal",
                listColor: .systemBlue,
                sourceTitle: "Sample",
                isSample: true
            ),
            ReminderItem(
                id: "s-rem-tomorrow",
                externalIdentifier: nil,
                title: "Book dentist appointment",
                notes: nil,
                url: nil,
                dueDate: tomorrow,
                hasDueTime: false,
                isCompleted: false,
                completionDate: nil,
                priority: .low,
                listID: "sample-rem-personal",
                listTitle: "Personal",
                listColor: .systemBlue,
                sourceTitle: "Sample",
                isSample: true
            ),
            ReminderItem(
                id: "s-rem-inbox-1",
                externalIdentifier: nil,
                title: "Organize desktop screenshots folder",
                notes: nil,
                url: nil,
                dueDate: nil,
                hasDueTime: false,
                isCompleted: false,
                completionDate: nil,
                priority: .none,
                listID: "sample-rem-inbox",
                listTitle: "Inbox",
                listColor: .systemPurple,
                sourceTitle: "Sample",
                isSample: true
            ),
        ]
    }

    private func applySampleReminders(for month: Date) {
        let cal = currentCalendar
        let settings = Settings.shared
        let now = Date()
        let rows = CalendarGridBuilder.buildMonth(for: month, calendar: cal)
        guard let firstDay = rows.first?.days.first?.date,
              let lastDay = rows.last?.days.last?.date
        else { return }

        let visible = sampleItems.filter { item in
            if item.isCompleted && !settings.showCompletedReminders { return false }
            return settings.isReminderListEnabled(item.listID)
        }

        let bucketed = Self.bucketReminders(
            visible,
            firstDay: firstDay,
            lastDay: lastDay,
            now: now,
            calendar: cal
        )
        monthRemindersByDayKey = bucketed.byDayKey
        overdueReminders = bucketed.overdue
        undatedReminders = bucketed.undated
    }

    #if KALO_DEV
    func loadScreenshotDemoData(referenceDate now: Date) {
        let cal = currentCalendar
        authState = .authorized
        lists = [
            ReminderListInfo(id: "demo-rem-work", title: "Work", sourceTitle: "iCloud", color: .systemOrange),
            ReminderListInfo(id: "demo-rem-personal", title: "Personal", sourceTitle: "iCloud", color: .systemBlue),
        ]
        sampleItems = Self.buildSampleReminders(calendar: cal, now: now)
        applySampleReminders(for: now)
    }
    #endif
}
