import Foundation

/// A date in the Chinese lunisolar calendar, computed from Kalo's embedded tables.
struct LunarDate: Equatable, Sendable {
    /// Gregorian year in which this lunar year begins (e.g. 2025 for 乙巳年).
    let lunarYear: Int
    /// Lunar month, 1...12.
    let month: Int
    /// Lunar day, 1...30.
    let day: Int
    let isLeapMonth: Bool

    /// 60-year cycle index, 1...60 (1984 = 甲子 = 1).
    var cycleYear: Int {
        ((lunarYear - 1984) % 60 + 60) % 60 + 1
    }

    var ganZhi: String {
        let stem = ChineseCalendarData.heavenlyStems[(cycleYear - 1) % 10]
        let branch = ChineseCalendarData.earthlyBranches[(cycleYear - 1) % 12]
        return stem + branch
    }

    var zodiac: String {
        ChineseCalendarData.zodiacAnimals[(cycleYear - 1) % 12]
    }

    var monthName: String {
        let base = ChineseCalendarData.lunarMonthNames[month - 1]
        return isLeapMonth ? "闰" + base : base
    }

    var dayName: String {
        ChineseCalendarData.lunarDayNames[day - 1]
    }

    var monthDayName: String { monthName + dayName }

    /// Compact label shown under the Gregorian day number:
    /// month name on the first day of a lunar month, day name otherwise.
    var shortLabel: String { day == 1 ? monthName : dayName }
}

/// Deterministic Chinese calendar engine backed by embedded 1900...2100 tables.
///
/// It deliberately does not use `Calendar(identifier: .chinese)` or `Calendar.current`, so results
/// are identical regardless of the user's system calendar, locale, or macOS/ICU version.
enum ChineseCalendar {
    static let minYear = ChineseCalendarData.minYear
    static let maxYear = ChineseCalendarData.maxYear

    // MARK: - Lunar date

    static func lunarDate(year: Int, month: Int, day: Int) -> LunarDate? {
        guard year >= minYear, year <= maxYear,
            month >= 1, month <= 12,
            day >= 1, day <= 31
        else { return nil }

        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let date = greg.date(from: DateComponents(year: year, month: month, day: day)),
            let base = greg.date(from: DateComponents(year: 1900, month: 1, day: 31))
        else { return nil }

        let offset = greg.dateComponents([.day], from: base, to: date).day ?? -1
        guard offset >= 0 else { return nil }
        return lunarDate(fromOffset: offset)
    }

    static func lunarDate(for date: Date, calendar: Calendar) -> LunarDate? {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }
        return lunarDate(year: y, month: m, day: d)
    }

    /// Walks the embedded tables by day offset from 1900-01-31. Internal so tests can scan every day.
    static func lunarDate(fromOffset offset: Int) -> LunarDate? {
        var remaining = offset
        var lunarYear = minYear
        while lunarYear <= maxYear {
            let days = lunarYearDays(lunarYear)
            if remaining < days { break }
            remaining -= days
            lunarYear += 1
        }
        guard lunarYear <= maxYear else { return nil }

        let leap = leapMonth(lunarYear)
        for month in 1...12 {
            let days = monthDays(lunarYear, month: month)
            if remaining < days {
                return LunarDate(
                    lunarYear: lunarYear, month: month, day: remaining + 1, isLeapMonth: false)
            }
            remaining -= days

            if leap == month {
                let days = leapMonthDays(lunarYear)
                if remaining < days {
                    return LunarDate(
                        lunarYear: lunarYear, month: month, day: remaining + 1, isLeapMonth: true)
                }
                remaining -= days
            }
        }
        return nil
    }

    // MARK: - Lunar table helpers

    private static func info(_ lunarYear: Int) -> UInt32 {
        guard lunarYear >= minYear, lunarYear <= maxYear else { return 0 }
        return ChineseCalendarData.lunarInfo[lunarYear - minYear]
    }

    static func leapMonth(_ lunarYear: Int) -> Int {
        Int(info(lunarYear) & 0xF)
    }

    static func leapMonthDays(_ lunarYear: Int) -> Int {
        guard leapMonth(lunarYear) != 0 else { return 0 }
        return (info(lunarYear) & 0x10000) != 0 ? 30 : 29
    }

    static func monthDays(_ lunarYear: Int, month: Int) -> Int {
        guard month >= 1, month <= 12 else { return 0 }
        return (info(lunarYear) & (0x10000 >> UInt32(month))) != 0 ? 30 : 29
    }

    static func lunarYearDays(_ lunarYear: Int) -> Int {
        var days = 348  // 12 * 29
        var mask: UInt32 = 0x8000
        while mask > 0x8 {
            if info(lunarYear) & mask != 0 { days += 1 }
            mask >>= 1
        }
        return days + leapMonthDays(lunarYear)
    }

    // MARK: - Solar terms

    static func solarTerm(year: Int, month: Int, day: Int) -> String? {
        guard year >= minYear, year <= maxYear else { return nil }
        let base = (year - minYear) * 24
        guard base + 24 <= ChineseCalendarData.solarTermDays.count else { return nil }
        for index in 0..<24 where ChineseCalendarData.solarTermMonths[index] == month {
            if Int(ChineseCalendarData.solarTermDays[base + index]) == day {
                return ChineseCalendarData.solarTermNames[index]
            }
        }
        return nil
    }

    static func solarTerm(for date: Date, calendar: Calendar) -> String? {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }
        return solarTerm(year: y, month: m, day: d)
    }

    // MARK: - Traditional festivals

    static func festival(for lunar: LunarDate) -> String? {
        if isNewYearsEve(lunar) { return "除夕" }
        guard !lunar.isLeapMonth else { return nil }

        switch (lunar.month, lunar.day) {
        case (1, 1): return "春节"
        case (1, 15): return "元宵节"
        case (2, 2): return "龙抬头"
        case (3, 3): return "上巳节"
        case (5, 5): return "端午节"
        case (7, 7): return "七夕节"
        case (7, 15): return "中元节"
        case (8, 15): return "中秋节"
        case (9, 9): return "重阳节"
        case (12, 8): return "腊八节"
        case (12, 23): return "小年"
        default: return nil
        }
    }

    static func isNewYearsEve(_ lunar: LunarDate) -> Bool {
        guard lunar.month == 12, !lunar.isLeapMonth else { return false }
        return lunar.day == monthDays(lunar.lunarYear, month: 12)
    }
}
