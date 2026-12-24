import Foundation

/// Controls which Chinese calendar annotations are shown in the month grid and headings.
struct CalendarAnnotationOptions: Equatable, Sendable {
    var showLunarCalendar: Bool = false
    var showSolarTerms: Bool = false
    var showStatutoryHolidays: Bool = false
    var holidaysByDate: [String: HolidayDay] = [:]

    static let none = CalendarAnnotationOptions()
}

struct CalendarDayLabel: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case festival
        case solarTerm
        case holiday
        case workday
        case lunar
    }

    let text: String
    let kind: Kind
}

enum CalendarDayBadge: Equatable, Sendable {
    case rest
    case work

    var text: String {
        switch self {
        case .rest: return "休"
        case .work: return "班"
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
    let label: CalendarDayLabel?
    let badge: CalendarDayBadge?
}

/// Resolves the small secondary label displayed under each day number.
enum CalendarAnnotations {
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
            return CalendarDayAnnotation(lunar: nil, label: nil, badge: nil)
        }

        let lunar = options.showLunarCalendar ? ChineseCalendar.lunarDate(year: y, month: m, day: d) : nil
        let festival = lunar.flatMap { ChineseCalendar.festival(for: $0) }
        let solarTerm = options.showSolarTerms ? ChineseCalendar.solarTerm(year: y, month: m, day: d) : nil
        let holiday = options.showStatutoryHolidays
            ? options.holidaysByDate[dateKey(year: y, month: m, day: d)]
            : nil

        var badge: CalendarDayBadge?
        var showsHolidayName = false
        if let holiday {
            if holiday.isOffDay {
                let isFirstDay = isFirstHolidayDay(
                    year: y,
                    month: m,
                    day: d,
                    holiday: holiday,
                    holidaysByDate: options.holidaysByDate
                )
                if isFirstDay {
                    showsHolidayName = !holiday.name.isEmpty
                } else if festival == nil {
                    badge = .rest
                }
            } else {
                badge = .work
            }
        }

        let label: CalendarDayLabel?
        if let festival {
            label = CalendarDayLabel(text: festival, kind: .festival)
        } else if let solarTerm {
            label = CalendarDayLabel(text: solarTerm, kind: .solarTerm)
        } else if showsHolidayName, let holiday {
            label = CalendarDayLabel(text: holiday.name, kind: .holiday)
        } else if let lunar {
            label = CalendarDayLabel(text: lunar.shortLabel, kind: .lunar)
        } else {
            label = nil
        }

        return CalendarDayAnnotation(lunar: lunar, label: label, badge: badge)
    }

    private static func isFirstHolidayDay(
        year: Int,
        month: Int,
        day: Int,
        holiday: HolidayDay,
        holidaysByDate: [String: HolidayDay]
    ) -> Bool {
        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let date = greg.date(from: DateComponents(year: year, month: month, day: day)),
              let previous = greg.date(byAdding: .day, value: -1, to: date)
        else { return true }
        let comps = greg.dateComponents([.year, .month, .day], from: previous)
        guard let py = comps.year, let pm = comps.month, let pd = comps.day else { return true }
        let key = dateKey(year: py, month: pm, day: pd)
        if let prev = holidaysByDate[key], prev.name == holiday.name, prev.isOffDay {
            return false
        }
        return true
    }

    static func label(for date: Date, calendar: Calendar, options: CalendarAnnotationOptions)
        -> CalendarDayLabel?
    {
        annotation(for: date, calendar: calendar, options: options).label
    }

    /// Longer single-line summary used in the selected-day heading and menu bar.
    static func summary(for date: Date, calendar: Calendar, options: CalendarAnnotationOptions)
        -> String?
    {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }

        let lunar =
            options.showLunarCalendar ? ChineseCalendar.lunarDate(year: y, month: m, day: d) : nil
        let festival = lunar.flatMap { ChineseCalendar.festival(for: $0) }
        let solarTerm =
            options.showSolarTerms ? ChineseCalendar.solarTerm(year: y, month: m, day: d) : nil
        let holiday =
            options.showStatutoryHolidays
            ? options.holidaysByDate[dateKey(year: y, month: m, day: d)]
            : nil

        if let festival { return festival }
        if let holiday, !holiday.isOffDay { return "调休上班" }
        if let solarTerm { return solarTerm }
        if let holiday, holiday.isOffDay, !holiday.name.isEmpty { return holiday.name }
        if let lunar { return lunar.monthDayName }
        return nil
    }
}
