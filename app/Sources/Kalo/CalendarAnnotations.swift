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

struct CalendarDayAnnotation: Equatable, Sendable {
    let lunar: LunarDate?
    let label: CalendarDayLabel?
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
            return CalendarDayAnnotation(lunar: nil, label: nil)
        }

        let lunar =
            options.showLunarCalendar ? ChineseCalendar.lunarDate(year: y, month: m, day: d) : nil
        let festival = lunar.flatMap { ChineseCalendar.festival(for: $0) }
        let solarTerm =
            options.showSolarTerms ? ChineseCalendar.solarTerm(year: y, month: m, day: d) : nil
        let holiday =
            options.showStatutoryHolidays
            ? options.holidaysByDate[dateKey(year: y, month: m, day: d)]
            : nil

        let label: CalendarDayLabel?
        if let festival {
            label = CalendarDayLabel(text: festival, kind: .festival)
        } else if let holiday, !holiday.isOffDay {
            label = CalendarDayLabel(text: "班", kind: .workday)
        } else if let solarTerm {
            label = CalendarDayLabel(text: solarTerm, kind: .solarTerm)
        } else if let holiday, holiday.isOffDay, !holiday.name.isEmpty {
            label = CalendarDayLabel(text: holiday.name, kind: .holiday)
        } else if let lunar {
            label = CalendarDayLabel(text: lunar.shortLabel, kind: .lunar)
        } else {
            label = nil
        }

        return CalendarDayAnnotation(lunar: lunar, label: label)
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
