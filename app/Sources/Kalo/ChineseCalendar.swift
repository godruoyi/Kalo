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

    private static let utcGregorian: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private static let baseDate: Date = utcGregorian.date(
        from: DateComponents(year: 1900, month: 1, day: 31))!

    /// Cumulative day offset from 1900-01-31 for the start of each lunar year (1900...2101).
    /// Precomputed once so both Gregorian -> Lunar and Lunar -> Gregorian lookups are O(1) / O(log N).
    private static let lunarYearStartOffsets: [Int] = {
        var offsets: [Int] = []
        offsets.reserveCapacity(maxYear - minYear + 2)
        var acc = 0
        for y in minYear...maxYear {
            offsets.append(acc)
            acc += lunarYearDays(y)
        }
        offsets.append(acc)
        return offsets
    }()

    // MARK: - Lunar date

    static func lunarDate(year: Int, month: Int, day: Int) -> LunarDate? {
        guard year >= minYear, year <= maxYear,
            month >= 1, month <= 12,
            day >= 1, day <= 31
        else { return nil }

        guard let date = utcGregorian.date(from: DateComponents(year: year, month: month, day: day))
        else { return nil }

        let offset = utcGregorian.dateComponents([.day], from: baseDate, to: date).day ?? -1
        guard offset >= 0 else { return nil }
        return lunarDate(fromOffset: offset)
    }

    static func lunarDate(for date: Date, calendar: Calendar) -> LunarDate? {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }
        return lunarDate(year: y, month: m, day: d)
    }

    /// Walks the embedded tables by day offset from 1900-01-31 using binary search over precomputed
    /// year offsets. Internal so tests can scan every day quickly.
    static func lunarDate(fromOffset offset: Int) -> LunarDate? {
        guard offset >= 0, offset < lunarYearStartOffsets[maxYear - minYear + 1] else { return nil }

        var lo = 0
        var hi = maxYear - minYear
        while lo < hi {
            let mid = (lo + hi + 1) >> 1
            if lunarYearStartOffsets[mid] <= offset {
                lo = mid
            } else {
                hi = mid - 1
            }
        }
        let lunarYear = minYear + lo
        var remaining = offset - lunarYearStartOffsets[lo]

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

    /// Converts a non-leap (or leap) Chinese lunar date back to a Gregorian `(year, month, day)`.
    static func gregorianDate(
        lunarYear: Int, month: Int, day: Int, isLeapMonth: Bool = false
    ) -> (year: Int, month: Int, day: Int)? {
        guard lunarYear >= minYear, lunarYear <= maxYear,
            month >= 1, month <= 12,
            day >= 1
        else { return nil }

        let leap = leapMonth(lunarYear)
        if isLeapMonth && leap != month { return nil }

        var offset = lunarYearStartOffsets[lunarYear - minYear]
        for m in 1..<month {
            offset += monthDays(lunarYear, month: m)
            if leap == m {
                offset += leapMonthDays(lunarYear)
            }
        }
        if isLeapMonth {
            offset += monthDays(lunarYear, month: month)
            guard day <= leapMonthDays(lunarYear) else { return nil }
        } else {
            guard day <= monthDays(lunarYear, month: month) else { return nil }
        }
        offset += (day - 1)

        guard let date = utcGregorian.date(byAdding: .day, value: offset, to: baseDate) else {
            return nil
        }
        let comps = utcGregorian.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }
        return (y, m, d)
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

    // MARK: - Popular Traditional Festivals

    static func festival(for lunar: LunarDate) -> String? {
        if isNewYearsEve(lunar) { return "除夕" }
        guard !lunar.isLeapMonth else { return nil }

        switch (lunar.month, lunar.day) {
        case (1, 1): return "春节"
        case (1, 15): return "元宵节"
        case (5, 5): return "端午节"
        case (7, 7): return "七夕节"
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
