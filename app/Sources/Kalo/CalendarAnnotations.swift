import Foundation

/// Controls secondary calendar layers (lunar / solar terms) and multi-country holiday overlays.
struct CalendarAnnotationOptions: Equatable, Sendable {
    var showLunarCalendar: Bool = false
    var showSolarTerms: Bool = false
    /// Ordered enabled holiday regions; the first region is the Primary region.
    var holidayRegions: [HolidayRegion] = []
    /// Whether to include popular non-statutory cultural festivals (e.g. Halloween, Valentine's Day).
    var showTraditionalFestivals: Bool = true
    /// Optional Mainland China dynamic statutory holiday & adjusted workday feed.
    var holidaysByDate: [String: HolidayDay] = [:]
    /// User-defined recurring custom holidays.
    var customHolidays: [CustomHoliday] = []
    /// Active UI language ("en" or "zh-Hans").
    var language: String = "en"
    /// Controls whether regional/traditional holidays render in their native language or follow `language`.
    var holidayNameStyle: HolidayNameStyle = .native

    /// Convenience bridge for tests or legacy call sites that enable Mainland China statutory holidays.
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

    init(
        showLunarCalendar: Bool = false,
        showSolarTerms: Bool = false,
        holidayRegions: [HolidayRegion] = [],
        showTraditionalFestivals: Bool = true,
        holidaysByDate: [String: HolidayDay] = [:],
        customHolidays: [CustomHoliday] = [],
        language: String = "en",
        holidayNameStyle: HolidayNameStyle = .native
    ) {
        self.showLunarCalendar = showLunarCalendar
        self.showSolarTerms = showSolarTerms
        self.holidayRegions = holidayRegions
        self.showTraditionalFestivals = showTraditionalFestivals
        self.holidaysByDate = holidaysByDate
        self.customHolidays = customHolidays
        self.language = language
        self.holidayNameStyle = holidayNameStyle
    }

    static let none = CalendarAnnotationOptions()
}

struct CalendarDayLabel: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// Primary region statutory holiday or primary traditional festival.
        case holiday
        /// Secondary region holiday, non-statutory observance, or custom holiday.
        case secondaryHoliday
        /// Mainland China adjusted workday.
        case workday
        /// One of the 24 Chinese solar terms.
        case solarTerm
        /// Chinese lunar day / month label.
        case lunar
    }

    let text: String
    let kind: Kind
}

enum CalendarDayBadge: Equatable, Sendable {
    case rest
    case work

    func text(language: String) -> String {
        if language == "zh-Hans" {
            switch self {
            case .rest: return "休"
            case .work: return "班"
            }
        }
        switch self {
        case .rest: return "Off"
        case .work: return "Wk"
        }
    }

    var kind: CalendarDayLabel.Kind {
        switch self {
        case .rest: return .holiday
        case .work: return .workday
        }
    }
}

struct CalendarDayAnnotation: Equatable, Sendable {
    let lunar: LunarDate?
    let solarTerm: String?
    /// Deduplicated, priority-sorted holidays for this date (shown in the selected-day strip & tooltip).
    let holidays: [ResolvedDayHoliday]
    /// Single compact label displayed under the day number in the month grid.
    let label: CalendarDayLabel?
    /// Number of additional non-workday holidays beyond the primary label shown in the cell.
    let extraHolidayCount: Int
    /// Top-right corner badge for the user's Primary region (statutory off-day or CN adjusted workday).
    let badge: CalendarDayBadge?
    /// Multi-line hover tooltip listing all holidays on this day.
    let tooltip: String?
}

/// Resolves month-grid labels, badges, tooltips, selected-day holiday strips, and menu-bar summaries.
enum CalendarAnnotations {
    private static let utcGregorian: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    static func dateKey(year: Int, month: Int, day: Int) -> String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func dateKey(for date: Date, calendar: Calendar) -> String? {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }
        return dateKey(year: y, month: m, day: d)
    }

    static func holiday(for date: Date, calendar: Calendar, holidaysByDate: [String: HolidayDay])
        -> HolidayDay?
    {
        guard let key = dateKey(for: date, calendar: calendar) else { return nil }
        return holidaysByDate[key]
    }

    static func annotation(
        for date: Date,
        calendar: Calendar,
        options: CalendarAnnotationOptions
    ) -> CalendarDayAnnotation {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day else {
            return CalendarDayAnnotation(
                lunar: nil, solarTerm: nil, holidays: [], label: nil,
                extraHolidayCount: 0, badge: nil, tooltip: nil
            )
        }

        let key = dateKey(year: y, month: m, day: d)
        let lunar = options.showLunarCalendar ? ChineseCalendar.lunarDate(year: y, month: m, day: d) : nil
        let solarTerm = options.showSolarTerms ? ChineseCalendar.solarTerm(year: y, month: m, day: d) : nil

        let holidays = WorldHolidayEngine.resolvedHolidays(
            year: y,
            month: m,
            day: d,
            regions: options.holidayRegions,
            includeTraditional: options.showTraditionalFestivals,
            chinaStatutoryByDate: options.holidaysByDate,
            customHolidays: options.customHolidays,
            language: options.language,
            nameStyle: options.holidayNameStyle
        )

        // Badge belongs strictly to the user's Primary region (first in `holidayRegions`) so adding
        // secondary countries for cross-border reference never misleads the user about their own days off.
        let primaryRegion = options.holidayRegions.first
        let badge: CalendarDayBadge?
        if let primaryRegion {
            if primaryRegion == .cn, let cnEntry = options.holidaysByDate[key] {
                badge = cnEntry.isOffDay ? .rest : .work
            } else if holidays.contains(where: { $0.isOffDayInPrimary }) {
                badge = .rest
            } else if holidays.contains(where: { $0.category == .adjustedWorkday && $0.isPrimaryRegion }) {
                badge = .work
            } else {
                badge = nil
            }
        } else {
            badge = nil
        }

        // Filter out adjustedWorkday for cell text label (the "班/Wk" badge already carries it).
        // Also collapse consecutive multi-day CN statutory spans (e.g. Oct 2-7 National Day) so only
        // the first day repeats the holiday name in the grid cell while every off-day keeps its "休" badge.
        let displayableHolidays = holidays.filter { $0.category != .adjustedWorkday }
        let gridHoliday = displayableHolidays.first { item in
            !isContinuationOfCNStatutorySpan(
                item: item,
                year: y,
                month: m,
                day: d,
                holidaysByDate: options.holidaysByDate
            )
        }

        let extraCount: Int
        if let gridHoliday {
            let distinctOthers = displayableHolidays.filter { $0.id != gridHoliday.id }
            extraCount = distinctOthers.count
        } else {
            extraCount = 0
        }

        let label: CalendarDayLabel?
        if let gridHoliday {
            let kind: CalendarDayLabel.Kind =
                (gridHoliday.isPrimaryRegion && gridHoliday.category == .statutory)
                || (gridHoliday.isPrimaryRegion && gridHoliday.category == .traditional)
                ? .holiday
                : .secondaryHoliday
            label = CalendarDayLabel(text: gridHoliday.shortName, kind: kind)
        } else if let solarTerm {
            label = CalendarDayLabel(text: solarTerm, kind: .solarTerm)
        } else if let lunar {
            label = CalendarDayLabel(text: lunar.shortLabel, kind: .lunar)
        } else {
            label = nil
        }

        let tooltip = buildTooltip(
            holidays: holidays,
            solarTerm: solarTerm,
            lunar: lunar,
            language: options.language
        )

        return CalendarDayAnnotation(
            lunar: lunar,
            solarTerm: solarTerm,
            holidays: holidays,
            label: label,
            extraHolidayCount: extraCount,
            badge: badge,
            tooltip: tooltip
        )
    }

    /// Returns `true` when `item` is solely a continuation day (day 2+) of a multi-day Mainland China
    /// statutory holiday span with no distinct festival on that specific day (e.g. Oct 2 of National Day).
    private static func isContinuationOfCNStatutorySpan(
        item: ResolvedDayHoliday,
        year: Int,
        month: Int,
        day: Int,
        holidaysByDate: [String: HolidayDay]
    ) -> Bool {
        guard item.regions == [.cn], item.category == .statutory else { return false }
        let key = dateKey(year: year, month: month, day: day)
        guard let current = holidaysByDate[key], current.isOffDay else { return false }

        // If an offline rule explicitly defines a festival on this exact day (e.g. Spring Festival
        // Day 1 following Eve), always show its name in the cell.
        let offlineToday = WorldHolidayEngine.occurrences(year: year, region: .cn)[key] ?? []
        if !offlineToday.isEmpty { return false }

        guard let date = utcGregorian.date(from: DateComponents(year: year, month: month, day: day)),
              let previous = utcGregorian.date(byAdding: .day, value: -1, to: date)
        else { return false }
        let comps = utcGregorian.dateComponents([.year, .month, .day], from: previous)
        guard let py = comps.year, let pm = comps.month, let pd = comps.day else { return false }
        let prevKey = dateKey(year: py, month: pm, day: pd)
        if let prev = holidaysByDate[prevKey], prev.name == current.name, prev.isOffDay {
            return true
        }
        return false
    }

    private static func buildTooltip(
        holidays: [ResolvedDayHoliday],
        solarTerm: String?,
        lunar: LunarDate?,
        language: String
    ) -> String? {
        guard !holidays.isEmpty else { return nil }
        var lines: [String] = []
        for h in holidays {
            let status: String
            if h.category == .adjustedWorkday {
                status = ""
            } else if h.isOffDay {
                status = " · " + L.t("Public Holiday", language: language)
            } else {
                status = ""
            }
            lines.append("\(h.flagPrefix) \(h.name)\(status)")
        }
        if let solarTerm {
            lines.append(solarTerm)
        }
        if let lunar {
            lines.append(lunar.monthDayName)
        }
        return lines.joined(separator: "\n")
    }

    static func label(for date: Date, calendar: Calendar, options: CalendarAnnotationOptions)
        -> CalendarDayLabel?
    {
        annotation(for: date, calendar: calendar, options: options).label
    }

    /// Compact single-line summary used in the menu bar when `showLunarInMenuBar` is enabled.
    static func summary(for date: Date, calendar: Calendar, options: CalendarAnnotationOptions)
        -> String?
    {
        let info = annotation(for: date, calendar: calendar, options: options)
        if let topHoliday = info.holidays.first(where: { $0.category != .adjustedWorkday }) {
            return topHoliday.name
        }
        if info.holidays.contains(where: { $0.category == .adjustedWorkday }) {
            return L.t("Adjusted Workday", language: options.language)
        }
        if let solarTerm = info.solarTerm { return solarTerm }
        if let lunar = info.lunar { return lunar.monthDayName }
        return nil
    }
}
