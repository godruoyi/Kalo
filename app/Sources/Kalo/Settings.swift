import AppKit
import Foundation
import ServiceManagement
import SwiftUI

enum FirstDayOfWeekOption: Int, CaseIterable, Identifiable {
    case system = 0
    case sunday = 1
    case monday = 2

    var id: Int { rawValue }

    var titleKey: String {
        switch self {
        case .system: return "System Default"
        case .sunday: return "Sunday"
        case .monday: return "Monday"
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum PopoverStyle: String, CaseIterable, Identifiable {
    case classic
    case soft

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .classic: return "Classic"
        case .soft: return "Soft"
        }
    }
}

enum EventListStyle: String, CaseIterable, Identifiable {
    case grouped
    case cards

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .grouped: return "Grouped"
        case .cards: return "Cards"
        }
    }
}

enum ReminderStyle: String, CaseIterable, Identifiable {
    case floatingCard
    case systemNotification
    case both

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .floatingCard: return "Floating Card"
        case .systemNotification: return "System Notification"
        case .both: return "Both"
        }
    }
}

enum ReminderLeadMinutes: Int, CaseIterable, Identifiable {
    case one = 1
    case two = 2
    case five = 5
    case ten = 10

    var id: Int { rawValue }
}

enum RemindersDisplayLayout: String, CaseIterable, Identifiable {
    case merged
    case separate

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .merged: return "Merged Timeline"
        case .separate: return "Separate Section"
        }
    }
}

struct WorldClockItem: Identifiable, Codable, Equatable, Hashable {
    var id: String { timeZoneIdentifier }
    let timeZoneIdentifier: String
    var customName: String

    var timeZone: TimeZone {
        TimeZone(identifier: timeZoneIdentifier) ?? .gmt
    }

    var displayName: String {
        if !customName.isEmpty { return customName }
        let parts = timeZoneIdentifier.split(separator: "/")
        return parts.last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? timeZoneIdentifier
    }
}

@MainActor
final class Settings: ObservableObject {
    static let shared = Settings()

    private let defaults: UserDefaults

    // MARK: - Menu Bar Config
    @Published var iconStyle: MenuBarIconStyle { didSet { save(iconStyle.rawValue, "iconStyle") } }
    @Published var showDate: Bool { didSet { save(showDate, "showDate") } }
    @Published var dateFormatStyle: MenuBarDateFormatStyle { didSet { save(dateFormatStyle.rawValue, "dateFormatStyle") } }
    @Published var showWeekday: Bool { didSet { save(showWeekday, "showWeekday") } }
    @Published var weekdayStyle: WeekdayStyle { didSet { save(weekdayStyle.rawValue, "weekdayStyle") } }
    @Published var showWeekNumber: Bool { didSet { save(showWeekNumber, "showWeekNumber") } }
    @Published var showTime: Bool { didSet { save(showTime, "showTime") } }
    @Published var use24HourClock: Bool { didSet { save(use24HourClock, "use24HourClock") } }
    @Published var showAMPM: Bool { didSet { save(showAMPM, "showAMPM") } }
    @Published var showSeconds: Bool { didSet { save(showSeconds, "showSeconds") } }
    @Published var useMonospacedDigits: Bool { didSet { save(useMonospacedDigits, "useMonospacedDigits") } }
    @Published var customFormat: String { didSet { save(customFormat, "customFormat") } }
    @Published var showNextEventInMenuBar: Bool { didSet { save(showNextEventInMenuBar, "showNextEventInMenuBar") } }
    @Published var nextEventMaxLength: Int { didSet { save(nextEventMaxLength, "nextEventMaxLength") } }
    @Published var showLunarInMenuBar: Bool { didSet { save(showLunarInMenuBar, "showLunarInMenuBar") } }

    // MARK: - Calendar Display
    @Published var showEventsInPopover: Bool { didSet { save(showEventsInPopover, "showEventsInPopover") } }
    @Published var eventListStyle: EventListStyle { didSet { save(eventListStyle.rawValue, "eventListStyle") } }
    @Published var firstDayOfWeek: FirstDayOfWeekOption { didSet { save(firstDayOfWeek.rawValue, "firstDayOfWeek") } }
    @Published var showCalendarWeekNumbers: Bool { didSet { save(showCalendarWeekNumbers, "showCalendarWeekNumbers") } }
    @Published var showLunarCalendar: Bool { didSet { save(showLunarCalendar, "showLunarCalendar") } }
    @Published var showSolarTerms: Bool { didSet { save(showSolarTerms, "showSolarTerms") } }
    /// Ordered enabled holiday regions; the first region is treated as the Primary region.
    @Published var holidayRegions: [HolidayRegion] {
        didSet {
            save(holidayRegions.map(\.rawValue), "holidayRegions")
            save(!holidayRegions.isEmpty, "showStatutoryHolidays")
        }
    }
    @Published var showTraditionalFestivals: Bool { didSet { save(showTraditionalFestivals, "showTraditionalFestivals") } }
    @Published var holidayNameStyle: HolidayNameStyle { didSet { save(holidayNameStyle.rawValue, "holidayNameStyle") } }
    @Published var customHolidays: [CustomHoliday] {
        didSet {
            if let data = try? JSONEncoder().encode(customHolidays) {
                defaults.set(data, forKey: "customHolidays")
            }
        }
    }
    /// Legacy bridge kept for compatibility.
    var showStatutoryHolidays: Bool {
        get { !holidayRegions.isEmpty }
        set {
            if newValue && holidayRegions.isEmpty {
                holidayRegions = [.cn]
            } else if !newValue {
                holidayRegions = []
            }
        }
    }
    @Published var showAllDayEvents: Bool { didSet { save(showAllDayEvents, "showAllDayEvents") } }
    @Published var showDeclinedEvents: Bool { didSet { save(showDeclinedEvents, "showDeclinedEvents") } }
    @Published var disabledCalendarIDs: Set<String> {
        didSet { save(Array(disabledCalendarIDs), "disabledCalendarIDs") }
    }
    /// Single-group quick focus filter (`nil` = all enabled calendars; non-nil = solo source group)
    @Published var activeCalendarGroup: String? {
        didSet {
            if let activeCalendarGroup {
                save(activeCalendarGroup, "activeCalendarGroup")
            } else {
                defaults.removeObject(forKey: "activeCalendarGroup")
            }
        }
    }
    @Published var useSampleEvents: Bool { didSet { save(useSampleEvents, "useSampleEvents") } }

    // MARK: - Meeting Reminders
    @Published var remindersEnabled: Bool { didSet { save(remindersEnabled, "remindersEnabled") } }
    @Published var reminderStyle: ReminderStyle { didSet { save(reminderStyle.rawValue, "reminderStyle") } }
    @Published var reminderLeadMinutes: ReminderLeadMinutes { didSet { save(reminderLeadMinutes.rawValue, "reminderLeadMinutes") } }
    @Published var remindOnlyWithMeetingLink: Bool { didSet { save(remindOnlyWithMeetingLink, "remindOnlyWithMeetingLink") } }
    @Published var reminderSoundEnabled: Bool { didSet { save(reminderSoundEnabled, "reminderSoundEnabled") } }

    // MARK: - Apple Reminders
    @Published var showRemindersInPopover: Bool { didSet { save(showRemindersInPopover, "showRemindersInPopover") } }
    @Published var remindersLayout: RemindersDisplayLayout { didSet { save(remindersLayout.rawValue, "remindersLayout") } }
    @Published var showOverdueRemindersOnToday: Bool { didSet { save(showOverdueRemindersOnToday, "showOverdueRemindersOnToday") } }
    @Published var showCompletedReminders: Bool { didSet { save(showCompletedReminders, "showCompletedReminders") } }
    @Published var showUndatedReminders: Bool { didSet { save(showUndatedReminders, "showUndatedReminders") } }
    @Published var showReminderIndicatorsInCalendar: Bool { didSet { save(showReminderIndicatorsInCalendar, "showReminderIndicatorsInCalendar") } }
    @Published var disabledReminderListIDs: Set<String> {
        didSet { save(Array(disabledReminderListIDs), "disabledReminderListIDs") }
    }

    // MARK: - World Clocks
    @Published var showWorldClocks: Bool { didSet { save(showWorldClocks, "showWorldClocks") } }
    @Published var worldClocks: [WorldClockItem] {
        didSet {
            if let data = try? JSONEncoder().encode(worldClocks) {
                defaults.set(data, forKey: "worldClocks")
            }
        }
    }

    // MARK: - General
    @Published var uiLanguage: String {
        didSet {
            save(uiLanguage, "uiLanguage")
            L.current = uiLanguage
        }
    }
    @Published var appearance: AppAppearance {
        didSet {
            save(appearance.rawValue, "appearance")
            NSApp?.appearance = appearance.nsAppearance
        }
    }
    @Published var popoverStyle: PopoverStyle { didSet { save(popoverStyle.rawValue, "popoverStyle") } }
    @Published var autoCheckUpdates: Bool { didSet { save(autoCheckUpdates, "autoCheckUpdates") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let defaultLang = Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") == true ? "zh-Hans" : "en"
        let savedLang = defaults.string(forKey: "uiLanguage") ?? defaultLang
        self.uiLanguage = savedLang
        L.current = savedLang

        self.iconStyle = MenuBarIconStyle(rawValue: defaults.string(forKey: "iconStyle") ?? "") ?? .dynamicDateBadge
        self.showDate = defaults.object(forKey: "showDate") as? Bool ?? true
        self.dateFormatStyle = MenuBarDateFormatStyle(rawValue: defaults.string(forKey: "dateFormatStyle") ?? "") ?? .monthDayShort
        self.showWeekday = defaults.object(forKey: "showWeekday") as? Bool ?? true
        self.weekdayStyle = WeekdayStyle(rawValue: defaults.string(forKey: "weekdayStyle") ?? "") ?? .short
        self.showWeekNumber = defaults.object(forKey: "showWeekNumber") as? Bool ?? false
        self.showTime = defaults.object(forKey: "showTime") as? Bool ?? true
        self.use24HourClock = defaults.object(forKey: "use24HourClock") as? Bool ?? true
        self.showAMPM = defaults.object(forKey: "showAMPM") as? Bool ?? true
        self.showSeconds = defaults.object(forKey: "showSeconds") as? Bool ?? false
        self.useMonospacedDigits = defaults.object(forKey: "useMonospacedDigits") as? Bool ?? true
        self.customFormat = defaults.string(forKey: "customFormat") ?? ""
        self.showNextEventInMenuBar = defaults.object(forKey: "showNextEventInMenuBar") as? Bool ?? true
        self.nextEventMaxLength = defaults.object(forKey: "nextEventMaxLength") as? Int ?? 20
        self.showLunarInMenuBar = defaults.object(forKey: "showLunarInMenuBar") as? Bool ?? false

        let isChineseDefault = (savedLang == "zh-Hans")
        self.showEventsInPopover = defaults.object(forKey: "showEventsInPopover") as? Bool ?? true
        self.eventListStyle = EventListStyle(rawValue: defaults.string(forKey: "eventListStyle") ?? "") ?? .grouped
        self.firstDayOfWeek = FirstDayOfWeekOption(rawValue: defaults.integer(forKey: "firstDayOfWeek")) ?? .monday
        self.showCalendarWeekNumbers = defaults.object(forKey: "showCalendarWeekNumbers") as? Bool ?? false
        self.showLunarCalendar = defaults.object(forKey: "showLunarCalendar") as? Bool ?? isChineseDefault
        self.showSolarTerms = defaults.object(forKey: "showSolarTerms") as? Bool ?? isChineseDefault

        if let savedRegions = defaults.stringArray(forKey: "holidayRegions") {
            self.holidayRegions = savedRegions.compactMap { HolidayRegion(rawValue: $0) }
        } else if let legacyStatutory = defaults.object(forKey: "showStatutoryHolidays") as? Bool {
            self.holidayRegions = legacyStatutory ? [.cn] : []
        } else if let inferred = HolidayRegion.fromLocale(.current) {
            self.holidayRegions = [inferred]
        } else {
            self.holidayRegions = isChineseDefault ? [.cn] : [.us]
        }
        self.showTraditionalFestivals = defaults.object(forKey: "showTraditionalFestivals") as? Bool ?? true
        self.holidayNameStyle = HolidayNameStyle(rawValue: defaults.string(forKey: "holidayNameStyle") ?? "") ?? .native
        if let customData = defaults.data(forKey: "customHolidays"),
           let decodedCustom = try? JSONDecoder().decode([CustomHoliday].self, from: customData)
        {
            self.customHolidays = decodedCustom
        } else {
            self.customHolidays = []
        }
        self.showAllDayEvents = defaults.object(forKey: "showAllDayEvents") as? Bool ?? true
        self.showDeclinedEvents = defaults.object(forKey: "showDeclinedEvents") as? Bool ?? false
        self.disabledCalendarIDs = Set(defaults.stringArray(forKey: "disabledCalendarIDs") ?? [])
        self.activeCalendarGroup = defaults.string(forKey: "activeCalendarGroup")
        self.useSampleEvents = defaults.object(forKey: "useSampleEvents") as? Bool ?? false

        self.remindersEnabled = defaults.object(forKey: "remindersEnabled") as? Bool ?? true
        self.reminderStyle = ReminderStyle(rawValue: defaults.string(forKey: "reminderStyle") ?? "") ?? .floatingCard
        self.reminderLeadMinutes = ReminderLeadMinutes(rawValue: defaults.integer(forKey: "reminderLeadMinutes")) ?? .two
        self.remindOnlyWithMeetingLink = defaults.object(forKey: "remindOnlyWithMeetingLink") as? Bool ?? true
        self.reminderSoundEnabled = defaults.object(forKey: "reminderSoundEnabled") as? Bool ?? true

        self.showRemindersInPopover = defaults.object(forKey: "showRemindersInPopover") as? Bool ?? true
        self.remindersLayout = RemindersDisplayLayout(rawValue: defaults.string(forKey: "remindersLayout") ?? "") ?? .merged
        self.showOverdueRemindersOnToday = defaults.object(forKey: "showOverdueRemindersOnToday") as? Bool ?? true
        self.showCompletedReminders = defaults.object(forKey: "showCompletedReminders") as? Bool ?? false
        self.showUndatedReminders = defaults.object(forKey: "showUndatedReminders") as? Bool ?? false
        self.showReminderIndicatorsInCalendar = defaults.object(forKey: "showReminderIndicatorsInCalendar") as? Bool ?? true
        self.disabledReminderListIDs = Set(defaults.stringArray(forKey: "disabledReminderListIDs") ?? [])

        self.showWorldClocks = defaults.object(forKey: "showWorldClocks") as? Bool ?? true
        if let data = defaults.data(forKey: "worldClocks"),
           let decoded = try? JSONDecoder().decode([WorldClockItem].self, from: data)
        {
            self.worldClocks = decoded
        } else {
            self.worldClocks = [
                WorldClockItem(timeZoneIdentifier: "America/Los_Angeles", customName: "San Francisco"),
                WorldClockItem(timeZoneIdentifier: "America/New_York", customName: "New York"),
                WorldClockItem(timeZoneIdentifier: "Europe/London", customName: "London"),
            ]
        }

        self.appearance = AppAppearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        self.popoverStyle = PopoverStyle(rawValue: defaults.string(forKey: "popoverStyle") ?? "") ?? .classic
        self.autoCheckUpdates = defaults.object(forKey: "autoCheckUpdates") as? Bool ?? true
    }

    var menuBarConfig: MenuBarConfig {
        MenuBarConfig(
            iconStyle: iconStyle,
            showDate: showDate,
            dateFormatStyle: dateFormatStyle,
            showWeekday: showWeekday,
            weekdayStyle: weekdayStyle,
            showWeekNumber: showWeekNumber,
            showTime: showTime,
            use24HourClock: use24HourClock,
            showAMPM: showAMPM,
            showSeconds: showSeconds,
            useMonospacedDigits: useMonospacedDigits,
            customFormat: customFormat,
            showNextEvent: showNextEventInMenuBar,
            nextEventMaxLength: nextEventMaxLength,
            showLunarDate: showLunarInMenuBar
        )
    }

    var effectiveLocale: Locale {
        Locale(identifier: uiLanguage == "zh-Hans" ? "zh_CN" : "en_US")
    }

    var effectiveCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = effectiveLocale
        switch firstDayOfWeek {
        case .system:
            cal.firstWeekday = Calendar.current.firstWeekday
        case .sunday:
            cal.firstWeekday = 1
        case .monday:
            cal.firstWeekday = 2
        }
        return cal
    }

    func annotationOptions(holidaysByDate: [String: HolidayDay]) -> CalendarAnnotationOptions {
        CalendarAnnotationOptions(
            showLunarCalendar: showLunarCalendar,
            showSolarTerms: showSolarTerms,
            holidayRegions: holidayRegions,
            showTraditionalFestivals: showTraditionalFestivals,
            holidaysByDate: holidaysByDate,
            customHolidays: customHolidays,
            language: uiLanguage,
            holidayNameStyle: holidayNameStyle
        )
    }

    func moveHolidayRegion(at index: Int, by delta: Int) {
        let target = index + delta
        guard holidayRegions.indices.contains(index),
              holidayRegions.indices.contains(target)
        else { return }
        holidayRegions.swapAt(index, target)
    }

    func applyPreset(_ preset: MenuBarPreset) {
        customFormat = ""
        switch preset {
        case .timeOnly:
            iconStyle = .none
            showDate = false
            showWeekday = false
            showWeekNumber = false
            showTime = true
            showSeconds = false
        case .dateAndTime:
            iconStyle = .dynamicDateBadge
            showDate = true
            showWeekday = true
            showWeekNumber = false
            showTime = true
            showSeconds = false
        case .fullWithSeconds:
            iconStyle = .calendarSymbol
            showDate = true
            showWeekday = true
            showWeekNumber = true
            showTime = true
            showSeconds = true
        case .weekAndDate:
            iconStyle = .dynamicDateBadge
            showDate = true
            showWeekday = true
            showWeekNumber = true
            showTime = false
            showSeconds = false
        }
    }

    func isCalendarEnabled(_ id: String) -> Bool {
        !disabledCalendarIDs.contains(id)
    }

    func isCalendarVisible(id: String, sourceTitle: String) -> Bool {
        guard isCalendarEnabled(id) else { return false }
        if let active = activeCalendarGroup, !active.isEmpty {
            let normalizedSource = sourceTitle.isEmpty ? L.t("Calendar") : sourceTitle
            return normalizedSource == active
        }
        return true
    }

    func setCalendarEnabled(_ id: String, enabled: Bool) {
        if enabled {
            disabledCalendarIDs.remove(id)
        } else {
            disabledCalendarIDs.insert(id)
        }
    }

    func isReminderListEnabled(_ id: String) -> Bool {
        !disabledReminderListIDs.contains(id)
    }

    func setReminderListEnabled(_ id: String, enabled: Bool) {
        if enabled {
            disabledReminderListIDs.remove(id)
        } else {
            disabledReminderListIDs.insert(id)
        }
    }

    // MARK: - Login Item
    var launchAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            objectWillChange.send()
        } catch {
            Log.error("Failed to update launch at login: \(error.localizedDescription)")
        }
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
    }
}

enum MenuBarPreset {
    case timeOnly
    case dateAndTime
    case fullWithSeconds
    case weekAndDate
}
