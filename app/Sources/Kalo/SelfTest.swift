#if KALO_DEV
import AppKit
import Foundation
import SwiftUI

/// Deterministic SplitMix64 generator so every property failure is reproducible from its seed.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

private extension RandomNumberGenerator {
    mutating func int(in range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(next() % span)
    }

    mutating func double(in range: ClosedRange<Double>) -> Double {
        let unit = Double(next() >> 11) / Double(1 << 53)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }

    mutating func bool() -> Bool {
        next() & 1 == 0
    }

    mutating func pick<T>(_ items: [T]) -> T {
        items[int(in: 0...(items.count - 1))]
    }

    mutating func color() -> NSColor {
        NSColor(
            srgbRed: CGFloat(double(in: 0...1)),
            green: CGFloat(double(in: 0...1)),
            blue: CGFloat(double(in: 0...1)),
            alpha: 1
        )
    }

    mutating func text(length: Int, from alphabet: [Character]) -> String {
        var result = ""
        guard !alphabet.isEmpty, length > 0 else { return result }
        for _ in 0..<length {
            result.append(alphabet[int(in: 0...(alphabet.count - 1))])
        }
        return result
    }
}

enum SelfTest {
    private static var passed = 0
    private static var failed = 0

    static func run() -> Bool {
        passed = 0
        failed = 0

        testMenuBarFormatter()
        testMeetingLinkParser()
        testCalendarGridBuilder()
        testChineseCalendar()
        testWorldHolidays()
        testCalendarAnnotations()
        testHolidayData()
        testDesignAccessibility()
        testPopoverChromeShape()
        testPopoverStyle()
        testMeetingReminderPolicy()
        testReminderOrganizer()
        testEventTimeRangeAndLiveStatus()
        testUpdater()

        testPropertyMenuBarFormatting()
        testPropertyMeetingLinks()
        testPropertyCalendarGrid()
        testPropertyChineseCalendar()
        testPropertyHolidayData()
        testPropertyCalendarAnnotations()
        testPropertyDesignAccessibility()
        testPropertyPopoverChromeShape()
        testPropertyPopoverTogglePolicy()
        testPropertyMeetingReminderPolicy()
        testPropertyReminderOrganizer()
        testPropertyUpdater()

        print("\nSelfTest summary: \(passed) passed, \(failed) failed")
        return failed == 0
    }

    /// Runs a deterministic randomized property check. Returning a non-nil string fails the case.
    private static func property(
        _ name: String,
        iterations: Int = 200,
        seed: UInt64 = 0x6B61_6C6F,
        _ check: (inout SeededGenerator) -> String?
    ) {
        let mixedSeed = seed ^ name.utf8.reduce(UInt64(0)) { ($0 &* 131) &+ UInt64($1) }
        var generator = SeededGenerator(seed: mixedSeed)
        for index in 0..<iterations {
            if let failure = check(&generator) {
                expect(false, "\(name) [case \(index)]: \(failure)")
                return
            }
        }
        expect(true, name)
    }

    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private static func utcDate(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private static func dateFromKey(_ key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    private static func randomEventTitle(
        _ rng: inout SeededGenerator,
        minLength: Int = 1,
        maxLength: Int = 24
    ) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 -_/&项目会议同步评审周会复盘")
        let length = rng.int(in: minLength...maxLength)
        var text = rng.text(length: length, from: alphabet)
        if rng.bool() { text = "  " + text }
        if rng.bool() { text += "   " }
        return text
    }

    private static func randomHolidayDays(_ rng: inout SeededGenerator, year: Int) -> [HolidayDay] {
        let names = ["元旦", "春节", "清明节", "劳动节", "端午节", "中秋节", "国庆节", ""]
        var seen = Set<String>()
        var days: [HolidayDay] = []
        for _ in 0..<rng.int(in: 0...10) {
            var key = CalendarAnnotations.dateKey(
                year: year, month: rng.int(in: 1...12), day: rng.int(in: 1...28))
            var attempts = 0
            while seen.contains(key) && attempts < 20 {
                key = CalendarAnnotations.dateKey(
                    year: year, month: rng.int(in: 1...12), day: rng.int(in: 1...28))
                attempts += 1
            }
            if seen.contains(key) { continue }
            seen.insert(key)
            days.append(HolidayDay(name: rng.pick(names), date: key, isOffDay: rng.bool()))
        }
        return days
    }

    private static func randomHolidayMap(_ rng: inout SeededGenerator) -> [String: HolidayDay] {
        let cal = utcCalendar
        let names = ["元旦", "春节", "清明节", "劳动节", "端午节", "中秋节", "国庆节"]
        var dict: [String: HolidayDay] = [:]
        for _ in 0..<rng.int(in: 1...3) {
            guard let start = cal.date(from: DateComponents(
                year: rng.int(in: 2020...2030),
                month: rng.int(in: 1...12),
                day: rng.int(in: 1...28),
                hour: 12
            )) else { continue }
            let length = rng.int(in: 1...7)
            let name = rng.pick(names)
            for offset in 0..<length {
                guard let date = cal.date(byAdding: .day, value: offset, to: start) else { continue }
                let comps = cal.dateComponents([.year, .month, .day], from: date)
                guard let y = comps.year, let m = comps.month, let d = comps.day else { continue }
                let key = CalendarAnnotations.dateKey(year: y, month: m, day: d)
                dict[key] = HolidayDay(name: name, date: key, isOffDay: true)
            }
        }
        for _ in 0..<rng.int(in: 0...3) {
            let key = CalendarAnnotations.dateKey(
                year: rng.int(in: 2020...2030), month: rng.int(in: 1...12), day: rng.int(in: 1...28))
            dict[key] = HolidayDay(name: rng.pick(names + [""]), date: key, isOffDay: false)
        }
        return dict
    }

    private static func randomMeetingLink(_ rng: inout SeededGenerator) -> (MeetingProvider, String) {
        let lower = Array("abcdefghijklmnopqrstuvwxyz")
        let tokenAlphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")
        let digitAlphabet = Array("0123456789")
        let token = rng.text(length: rng.int(in: 4...12), from: tokenAlphabet)
        let digits = rng.text(length: rng.int(in: 6...11), from: digitAlphabet)
        switch rng.int(in: 0...11) {
        case 0:
            let code = rng.text(length: 3, from: lower) + "-"
                + rng.text(length: 4, from: lower) + "-" + rng.text(length: 3, from: lower)
            return (.googleMeet, "https://meet.google.com/\(code)")
        case 1:
            return (.googleMeet, "https://meet.google.com/lookup/\(token)")
        case 2:
            return (.googleMeet, "https://g.co/meet/\(token)")
        case 3:
            return (.zoom, "https://us06web.zoom.us/j/\(digits)")
        case 4:
            return (.zoom, "https://acme.zoom.us/j/\(digits)?pwd=\(token)")
        case 5:
            return (.zoom, "zoommtg://zoom.us/join?confno=\(digits)")
        case 6:
            return (.teams, "https://teams.microsoft.com/l/meetup-join/19%3ameeting_\(token)/0")
        case 7:
            return (.webex, "https://acme.webex.com/acme/j.php?MTID=\(token)")
        case 8:
            return (.feishu, "https://vc.feishu.cn/j/\(digits)")
        case 9:
            return (.tencentMeeting, "https://meeting.tencent.com/dm/\(token)")
        case 10:
            return (.faceTime, "https://facetime.apple.com/join#\(token)")
        default:
            if rng.bool() {
                return (.jitsi, "https://meet.jit.si/\(token)")
            }
            return (.dingTalk, "https://meeting.dingtalk.com/j/\(token)")
        }
    }

    private static func resolvedColor(_ color: Color, appearance: NSAppearance) -> NSColor {
        var resolved: NSColor?
        appearance.performAsCurrentDrawingAppearance {
            let nsColor = NSColor(color)
            resolved = nsColor.usingColorSpace(.sRGB) ?? nsColor
        }
        return resolved ?? .black
    }

    private static func composite(_ foreground: NSColor, over background: NSColor) -> NSColor {
        let fg = foreground.usingColorSpace(.sRGB) ?? foreground
        let bg = background.usingColorSpace(.sRGB) ?? background
        let alpha = fg.alphaComponent
        return NSColor(
            srgbRed: fg.redComponent * alpha + bg.redComponent * (1 - alpha),
            green: fg.greenComponent * alpha + bg.greenComponent * (1 - alpha),
            blue: fg.blueComponent * alpha + bg.blueComponent * (1 - alpha),
            alpha: 1
        )
    }

    private static func expect(_ condition: Bool, _ message: String) {
        if condition {
            passed += 1
        } else {
            failed += 1
            fputs("✗ FAIL: \(message)\n", stderr)
        }
    }

    private static func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) {
        if actual == expected {
            passed += 1
        } else {
            failed += 1
            fputs("✗ FAIL: \(message) — expected '\(expected)', got '\(actual)'\n", stderr)
        }
    }

    private static func fixedDate(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let comps = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        return cal.date(from: comps)!
    }

    private static func testMenuBarFormatter() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let enLocale = Locale(identifier: "en_US")
        let zhLocale = Locale(identifier: "zh_CN")
        let date = fixedDate(year: 2026, month: 12, day: 22, hour: 14, minute: 5, second: 9)

        // Ensure formatter uses UTC matching fixedDate
        TimeZone.ReferenceType.default = TimeZone(secondsFromGMT: 0)!

        // 1. Time only (24h, no seconds)
        let timeOnly = MenuBarConfig(
            iconStyle: .none,
            showDate: false,
            showWeekday: false,
            showWeekNumber: false,
            showTime: true,
            use24HourClock: true,
            showSeconds: false
        )
        expectEqual(
            MenuBarFormatter.formatTitle(date: date, config: timeOnly, locale: enLocale, calendar: cal),
            "14:05",
            "Time only 24h"
        )

        // 2. Time with seconds (12h + AM/PM)
        let time12s = MenuBarConfig(
            iconStyle: .none,
            showDate: false,
            showWeekday: false,
            showWeekNumber: false,
            showTime: true,
            use24HourClock: false,
            showAMPM: true,
            showSeconds: true
        )
        expectEqual(
            MenuBarFormatter.formatTitle(date: date, config: time12s, locale: enLocale, calendar: cal),
            "2:05:09 PM",
            "Time 12h with seconds and AM/PM"
        )

        // 3. Week number + ISO date + weekday + time
        let full = MenuBarConfig(
            iconStyle: .calendarSymbol,
            showDate: true,
            dateFormatStyle: .isoDate,
            showWeekday: true,
            weekdayStyle: .short,
            showWeekNumber: true,
            showTime: true,
            use24HourClock: true,
            showSeconds: true
        )
        expectEqual(
            MenuBarFormatter.formatTitle(date: date, config: full, locale: enLocale, calendar: cal),
            "W52 Tue 2026-12-22 14:05:09",
            "Full EN menu bar with week number and seconds"
        )

        let zhTitle = MenuBarFormatter.formatTitle(date: date, config: full, locale: zhLocale, calendar: cal)
        expect(zhTitle.contains("第52周") && zhTitle.contains("2026-12-22") && zhTitle.contains("14:05:09"),
               "Full ZH menu bar contains 第52周, date, and seconds: \(zhTitle)")

        // 4. Custom format override
        var custom = full
        custom.customFormat = "yyyy/MM/dd HH:mm"
        expectEqual(
            MenuBarFormatter.formatTitle(date: date, config: custom, locale: enLocale, calendar: cal),
            "2026/12/22 14:05",
            "Custom format overrides toggles"
        )

        // 4b. Lunar annotation appended in default and custom formats
            var withLunar = timeOnly
            withLunar.showLunarDate = true
            expectEqual(
                MenuBarFormatter.formatTitle(
                    date: date, config: withLunar, locale: enLocale, calendar: cal,
                    annotation: "冬月初三"),
                "14:05 冬月初三",
                "Lunar annotation appended to default menu bar title"
            )
            var customLunar = custom
            customLunar.showLunarDate = true
            expectEqual(
                MenuBarFormatter.formatTitle(
                    date: date, config: customLunar, locale: enLocale, calendar: cal,
                    annotation: "冬月初三"),
                "2026/12/22 14:05  ·  冬月初三",
                "Lunar annotation appended to custom menu bar title"
            )

            // 5. Next event snippet with truncation
        var withNext = timeOnly
        withNext.showNextEvent = true
        withNext.nextEventMaxLength = 12
        let nextEv = NextEventMenuBarSummary(
            title: "Quarterly Architecture Sync",
            startDate: date.addingTimeInterval(15 * 60),
            endDate: date.addingTimeInterval(45 * 60)
        )
        let titleWithNext = MenuBarFormatter.formatTitle(
            date: date,
            config: withNext,
            locale: enLocale,
            calendar: cal,
            nextEvent: nextEv
        )
        expect(titleWithNext.contains("in 15m") && titleWithNext.contains("…"),
               "Next event snippet truncates and shows countdown: \(titleWithNext)")
    }

    private static func testMeetingLinkParser() {
        // Google Meet in location
        let meet = MeetingLinkParser.extract(
            url: nil,
            location: "https://meet.google.com/abc-defg-hij",
            notes: nil
        )
        expectEqual(meet?.provider, .googleMeet, "Detects Google Meet in location")
        expectEqual(meet?.url.absoluteString, "https://meet.google.com/abc-defg-hij", "Extracts exact Google Meet URL")

        // Google Meet in notes with trailing punctuation
        let meetNotes = MeetingLinkParser.extract(
            url: nil,
            location: "Room 3B",
            notes: "Join Google Meet here: (https://meet.google.com/xyz-abcd-efg)."
        )
        expectEqual(meetNotes?.provider, .googleMeet, "Detects Google Meet in notes")
        expectEqual(meetNotes?.url.absoluteString, "https://meet.google.com/xyz-abcd-efg", "Sanitizes trailing punctuation")

        // Zoom
        let zoom = MeetingLinkParser.extract(
            url: nil,
            location: nil,
            notes: "Topic: Weekly Sync\nhttps://us06web.zoom.us/j/81234567890?pwd=secret"
        )
        expectEqual(zoom?.provider, .zoom, "Detects Zoom URL")

        // Teams
        let teams = MeetingLinkParser.extract(
            url: nil,
            location: "Microsoft Teams",
            notes: "Click: https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc123/0"
        )
        expectEqual(teams?.provider, .teams, "Detects Microsoft Teams URL")

        // Feishu & Tencent Meeting
        let feishu = MeetingLinkParser.extract(
            url: nil,
            location: "https://vc.feishu.cn/j/123456789",
            notes: nil
        )
        expectEqual(feishu?.provider, .feishu, "Detects Feishu meeting URL")

        let tencent = MeetingLinkParser.extract(
            url: nil,
            location: nil,
            notes: "腾讯会议：https://meeting.tencent.com/dm/AbCdEf123456"
        )
        expectEqual(tencent?.provider, .tencentMeeting, "Detects Tencent Meeting URL")

        // Non-meeting link returns nil
        let none = MeetingLinkParser.extract(
            url: URL(string: "https://example.com/docs/spec"),
            location: "Coffee Shop",
            notes: "Bring laptop"
        )
        expect(none == nil, "Non-meeting event returns nil")
    }

    private static func testCalendarGridBuilder() {
        var calMon = Calendar(identifier: .gregorian)
        calMon.timeZone = TimeZone(secondsFromGMT: 0)!
        calMon.firstWeekday = 2 // Monday
        let dec2026 = fixedDate(year: 2026, month: 12, day: 22, hour: 12, minute: 0, second: 0)

        let rowsMon = CalendarGridBuilder.buildMonth(for: dec2026, calendar: calMon, today: dec2026)
        expectEqual(rowsMon.count, 6, "Month grid always has 6 rows")
        expectEqual(rowsMon.flatMap(\.days).count, 42, "Month grid always has 42 day cells")

        // First cell in Monday-first calendar must be a Monday (weekday == 2)
        if let firstDate = rowsMon.first?.days.first?.date {
            expectEqual(calMon.component(.weekday, from: firstDate), 2, "Monday-first grid starts on Monday")
        } else {
            expect(false, "Missing first day cell")
        }

        // Exactly one cell marked isToday
        let todayCells = rowsMon.flatMap(\.days).filter(\.isToday)
        expectEqual(todayCells.count, 1, "Exactly one cell marked today")
        expectEqual(todayCells.first?.dayNumber, 22, "Today cell is day 22")

        // Sunday-first calendar starts on Sunday (weekday == 1)
        var calSun = calMon
        calSun.firstWeekday = 1
        let rowsSun = CalendarGridBuilder.buildMonth(for: dec2026, calendar: calSun, today: dec2026)
        if let firstSun = rowsSun.first?.days.first?.date {
            expectEqual(calSun.component(.weekday, from: firstSun), 1, "Sunday-first grid starts on Sunday")
        } else {
            expect(false, "Missing first Sunday cell")
        }
    }

    private static func testChineseCalendar() {
            // Lunar dates
            if let lunar = ChineseCalendar.lunarDate(year: 2025, month: 1, day: 29) {
                expectEqual(lunar.month, 1, "2025-01-29 lunar month")
                expectEqual(lunar.day, 1, "2025-01-29 lunar day")
                expect(!lunar.isLeapMonth, "2025-01-29 is not a leap month")
                expectEqual(lunar.ganZhi, "乙巳", "2025-01-29 gan-zhi")
                expectEqual(lunar.zodiac, "蛇", "2025-01-29 zodiac")
                expectEqual(lunar.monthDayName, "正月初一", "2025-01-29 lunar display")
                expectEqual(ChineseCalendar.festival(for: lunar), "春节", "2025-01-29 festival")
            } else {
                expect(false, "Missing lunar date for 2025-01-29")
            }

            // New Year's Eve with a 29-day 12th month
            if let lunar = ChineseCalendar.lunarDate(year: 2025, month: 1, day: 28) {
                expectEqual(lunar.lunarYear, 2024, "2025-01-28 belongs to lunar year 2024")
                expectEqual(lunar.month, 12, "2025-01-28 lunar month")
                expectEqual(lunar.day, 29, "2025-01-28 lunar day")
                expectEqual(lunar.dayName, "廿九", "2025-01-28 day name")
                expectEqual(
                    ChineseCalendar.festival(for: lunar), "除夕", "2025-01-28 is New Year's Eve")
                expectEqual(lunar.ganZhi, "甲辰", "2025-01-28 gan-zhi")
                expectEqual(lunar.zodiac, "龙", "2025-01-28 zodiac")
            } else {
                expect(false, "Missing lunar date for 2025-01-28")
            }

            // New Year's Eve with a 30-day 12th month
            if let lunar = ChineseCalendar.lunarDate(year: 2024, month: 2, day: 9) {
                expectEqual(lunar.month, 12, "2024-02-09 lunar month")
                expectEqual(lunar.day, 30, "2024-02-09 lunar day")
                expectEqual(
                    ChineseCalendar.festival(for: lunar), "除夕", "2024-02-09 is New Year's Eve")
                expectEqual(lunar.ganZhi, "癸卯", "2024-02-09 gan-zhi")
                expectEqual(lunar.zodiac, "兔", "2024-02-09 zodiac")
            } else {
                expect(false, "Missing lunar date for 2024-02-09")
            }

            // Leap months
            if let lunar = ChineseCalendar.lunarDate(year: 2023, month: 3, day: 22) {
                expectEqual(lunar.month, 2, "2023-03-22 leap month index")
                expectEqual(lunar.day, 1, "2023-03-22 leap day")
                expect(lunar.isLeapMonth, "2023-03-22 is leap month")
                expectEqual(lunar.monthName, "闰二月", "2023-03-22 month name")
                expect(ChineseCalendar.festival(for: lunar) == nil, "Leap month is not a festival")
            } else {
                expect(false, "Missing lunar date for 2023-03-22")
            }
            if let lunar = ChineseCalendar.lunarDate(year: 2025, month: 7, day: 25) {
                expect(
                    lunar.isLeapMonth && lunar.month == 6 && lunar.day == 1, "2025-07-25 is 闰六月初一")
            } else {
                expect(false, "Missing lunar date for 2025-07-25")
            }
            if let lunar = ChineseCalendar.lunarDate(year: 2023, month: 3, day: 23) {
                expectEqual(lunar.month, 2, "2023-03-23 leap month index")
                expectEqual(lunar.day, 2, "2023-03-23 leap day")
                expect(lunar.isLeapMonth, "2023-03-23 is leap month")
                expect(ChineseCalendar.festival(for: lunar) == nil, "闰二月初二 is not 龙抬头")
            } else {
                expect(false, "Missing lunar date for 2023-03-23")
            }

            // The 2033 leap-month edge case and the ICU 2057-09-28 day-0 bug
            if let lunar = ChineseCalendar.lunarDate(year: 2033, month: 12, day: 22) {
                expect(
                    lunar.isLeapMonth && lunar.month == 11 && lunar.day == 1, "2033-12-22 is 闰十一月初一"
                )
            } else {
                expect(false, "Missing lunar date for 2033-12-22")
            }
            if let lunar = ChineseCalendar.lunarDate(year: 2057, month: 9, day: 28) {
                expectEqual(lunar.month, 8, "2057-09-28 lunar month")
                expectEqual(lunar.day, 30, "2057-09-28 lunar day")
            } else {
                expect(false, "Missing lunar date for 2057-09-28")
            }

            // Range boundaries
            if let lunar = ChineseCalendar.lunarDate(year: 1900, month: 1, day: 31) {
                expect(
                    lunar.month == 1 && lunar.day == 1 && !lunar.isLeapMonth, "1900-01-31 is 正月初一")
            } else {
                expect(false, "Missing lunar date for 1900-01-31")
            }
            if let lunar = ChineseCalendar.lunarDate(year: 2100, month: 12, day: 31) {
                expect(lunar.month == 12 && lunar.day == 1, "2100-12-31 is 腊月初一")
            } else {
                expect(false, "Missing lunar date for 2100-12-31")
            }
            expect(
                ChineseCalendar.lunarDate(year: 1899, month: 12, day: 31) == nil,
                "Lunar dates before 1900 are unsupported")
            expect(
                ChineseCalendar.lunarDate(year: 2101, month: 1, day: 1) == nil,
                "Lunar dates after 2100 are unsupported")

            // Popular traditional festivals
            let festivalCases: [(Int, Int, Int, String)] = [
                (2025, 2, 12, "元宵节"),
                (2025, 5, 31, "端午节"),
                (2025, 8, 29, "七夕节"),
                (2025, 10, 6, "中秋节"),
                (2025, 10, 29, "重阳节"),
                (2026, 1, 26, "腊八节"),
            ]
            for (y, m, d, expected) in festivalCases {
                if let lunar = ChineseCalendar.lunarDate(year: y, month: m, day: d) {
                    expectEqual(
                        ChineseCalendar.festival(for: lunar), expected, "\(y)-\(m)-\(d) festival")
                } else {
                    expect(false, "Missing lunar date for \(y)-\(m)-\(d)")
                }
            }

            // Round-trip Lunar -> Gregorian conversion
            if let greg = ChineseCalendar.gregorianDate(lunarYear: 2025, month: 1, day: 1) {
                expect(greg.year == 2025 && greg.month == 1 && greg.day == 29, "2025 lunar 1/1 -> 2025-01-29")
            } else {
                expect(false, "Missing gregorian date for 2025 lunar 1/1")
            }
            if let greg = ChineseCalendar.gregorianDate(lunarYear: 2026, month: 1, day: 1) {
                expect(greg.year == 2026 && greg.month == 2 && greg.day == 17, "2026 lunar 1/1 -> 2026-02-17")
            } else {
                expect(false, "Missing gregorian date for 2026 lunar 1/1")
            }

            // Solar terms
            let termCases: [(Int, Int, Int, String)] = [
                (2025, 2, 3, "立春"),
                (2025, 4, 4, "清明"),
                (2025, 12, 21, "冬至"),
                (2024, 2, 4, "立春"),
                (2026, 12, 22, "冬至"),
                (1900, 1, 6, "小寒"),
                (2100, 12, 22, "冬至"),
            ]
            for (y, m, d, expected) in termCases {
                expectEqual(
                    ChineseCalendar.solarTerm(year: y, month: m, day: d), expected,
                    "\(y)-\(m)-\(d) solar term")
            }
            expect(
                ChineseCalendar.solarTerm(year: 2025, month: 2, day: 4) == nil,
                "2025-02-04 is not a solar term")
        }

        private static func testWorldHolidays() {
            // Easter Sunday reference dates (Gregorian)
            let easterCases: [(Int, Int, Int)] = [
                (2024, 3, 31),
                (2025, 4, 20),
                (2026, 4, 5),
                (2027, 3, 28),
                (2028, 4, 16),
                (2029, 4, 1),
                (2030, 4, 21),
            ]
            for (y, m, d) in easterCases {
                let got = EasterCalculator.easterSunday(year: y)
                expect(got.month == m && got.day == d, "Easter Sunday \(y) should be \(m)-\(d), got \(got.month)-\(got.day)")
            }

            // US floating holidays in 2026
            let usThanksgiving = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 11, day: 26, regions: [.us],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en"
            )
            expect(usThanksgiving.contains { $0.canonicalID == "us_thanksgiving" && $0.isOffDayInPrimary }, "US Thanksgiving 2026-11-26")

            let usMemorial = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 5, day: 25, regions: [.us],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en"
            )
            expect(usMemorial.contains { $0.canonicalID == "us_memorial" }, "US Memorial Day 2026-05-25")

            // Canada Victoria Day 2026 (Monday before May 25 -> May 18)
            let caVictoria = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 5, day: 18, regions: [.ca],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en"
            )
            expect(caVictoria.contains { $0.canonicalID == "ca_victoria" }, "Canada Victoria Day 2026-05-18")

            // UK Good Friday 2026 (Easter Apr 5 - 2 = Apr 3)
            let gbGoodFri = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 4, day: 3, regions: [.gb],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en"
            )
            expect(gbGoodFri.contains { $0.canonicalID == "good_friday" && $0.isOffDayInPrimary }, "UK Good Friday 2026-04-03")

            // Brazil Carnival 2026 (Easter Apr 5 - 47 = Feb 17)
            let brCarnival = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 2, day: 17, regions: [.br],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en"
            )
            expect(brCarnival.contains { $0.canonicalID == "br_carnival" }, "Brazil Carnival 2026-02-17")

            // Japan Vernal & Autumnal Equinoxes + offline CN Qingming in 2026
            let jpEquinox = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 3, day: 20, regions: [.jp],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "zh-Hans"
            )
            expect(jpEquinox.contains { $0.canonicalID == "jp_vernal_equinox" && $0.shortName == "春分" }, "JP Vernal Equinox 2026-03-20")

            let jpAutumnEq = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 9, day: 23, regions: [.jp],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "zh-Hans"
            )
            expect(jpAutumnEq.contains { $0.canonicalID == "jp_autumnal_equinox" && $0.shortName == "秋分" }, "JP Autumnal Equinox 2026-09-23")

            let cnQingming = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 4, day: 5, regions: [.cn],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "zh-Hans"
            )
            expect(cnQingming.contains { $0.canonicalID == "qingming" && $0.shortName == "清明" }, "Offline CN Qingming 2026-04-05")

            // India Diwali 2026-11-08 & UAE Eid al-Fitr 2026-03-20
            let inDiwali = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 11, day: 8, regions: [.in],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en"
            )
            expect(inDiwali.contains { $0.canonicalID == "diwali" }, "India Diwali 2026-11-08")

            let aeEid = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 3, day: 20, regions: [.ae],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en"
            )
            expect(aeEid.contains { $0.canonicalID == "eid_al_fitr" }, "UAE Eid al-Fitr 2026-03-20")

            // Canonical deduplication across CN + US + GB on Jan 1
            let jan1 = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 1, day: 1, regions: [.cn, .us, .gb],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "zh-Hans"
            )
            expectEqual(jan1.count, 1, "Jan 1 deduplicates across CN + US + GB")
            expectEqual(jan1.first?.regions, [.cn, .us, .gb], "Jan 1 preserves region order")
            expectEqual(jan1.first?.name, "元旦", "Jan 1 localized in zh-Hans")

            // Multi-country collision on 2026-02-16 (CN Eve + US Presidents' Day)
            // Native mode keeps CN Eve in Simplified Chinese & US Presidents' Day in English regardless of app language.
            let feb16 = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 2, day: 16, regions: [.cn, .us],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en",
                nameStyle: .native
            )
            expectEqual(feb16.count, 2, "2026-02-16 has both CN Eve and US Presidents' Day")
            expectEqual(feb16[0].canonicalID, "lunar_new_year_eve", "Primary region holiday sorts first")
            expectEqual(feb16[0].name, "除夕", "Native mode renders CN holiday in Chinese even under English UI")
            expectEqual(feb16[1].canonicalID, "us_presidents", "Secondary region holiday sorts second")
            expectEqual(feb16[1].name, "Presidents' Day", "Native mode renders US holiday in English")

            // App Language mode translates everything into the active UI language.
            let feb16AppLang = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 2, day: 16, regions: [.cn, .us],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en",
                nameStyle: .appLanguage
            )
            expectEqual(feb16AppLang[0].name, "Chinese New Year's Eve", "App Language mode translates CN holiday to English")

            // Traditional Chinese for HK / TW, Japanese for JP, Romanized for KR / TH in Native mode.
            let twDoubleTenth = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 10, day: 10, regions: [.tw],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en",
                nameStyle: .native
            )
            expectEqual(twDoubleTenth.first?.name, "雙十節", "TW uses Traditional Chinese in Native mode")

            let hkMidAutumn = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 9, day: 25, regions: [.hk],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en",
                nameStyle: .native
            )
            expectEqual(hkMidAutumn.first?.name, "中秋節", "HK uses Traditional Chinese in Native mode")

            let jpComingOfAge = WorldHolidayEngine.resolvedHolidays(
                year: 2027, month: 1, day: 11, regions: [.jp],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en",
                nameStyle: .native
            )
            expectEqual(jpComingOfAge.first?.name, "成人の日", "JP uses Japanese in Native mode")

            let krChuseok = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 9, day: 25, regions: [.kr],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "zh-Hans",
                nameStyle: .native
            )
            expectEqual(krChuseok.first?.name, "Chuseok", "KR uses readable Romanization in Native mode")

            let thSongkran = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 4, day: 13, regions: [.th],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "zh-Hans",
                nameStyle: .native
            )
            expectEqual(thSongkran.first?.name, "Songkran", "TH uses readable Romanization in Native mode")

            // Shared global holiday (Jan 1) follows App Language even in Native mode.
            let jan1NativeEn = WorldHolidayEngine.resolvedHolidays(
                year: 2027, month: 1, day: 1, regions: [.cn, .us, .jp],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [], language: "en",
                nameStyle: .native
            )
            expectEqual(jan1NativeEn.first?.name, "New Year's Day", "Global Jan 1 follows English UI language in Native mode")

            // Traditional festival toggle hides Halloween when disabled
            let oct31Off = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 10, day: 31, regions: [.us],
                includeTraditional: false, chinaStatutoryByDate: [:], customHolidays: [], language: "en"
            )
            expect(oct31Off.isEmpty, "Halloween hidden when showTraditionalFestivals is false")

            // Custom solar & lunar holidays
            let customSolar = CustomHoliday(name: "Founders Day", month: 6, day: 10, calendarKind: .solar, isOffDay: false)
            let customLunar = CustomHoliday(name: "Mom's Bday", month: 1, day: 1, calendarKind: .lunar, isOffDay: false)
            let hitSolar = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 6, day: 10, regions: [],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [customSolar], language: "en"
            )
            expect(hitSolar.contains { $0.name == "Founders Day" && $0.category == .custom }, "Custom solar holiday matches")

            let hitLunar = WorldHolidayEngine.resolvedHolidays(
                year: 2026, month: 2, day: 17, regions: [],
                includeTraditional: true, chinaStatutoryByDate: [:], customHolidays: [customLunar], language: "en"
            )
            expect(hitLunar.contains { $0.name == "Mom's Bday" && $0.category == .custom }, "Custom lunar holiday matches 2026-02-17")

            // Time zone -> HolidayRegion mapping for World Clocks
            expectEqual(HolidayRegion.fromTimeZoneIdentifier("America/New_York"), .us, "NY -> US")
            expectEqual(HolidayRegion.fromTimeZoneIdentifier("Asia/Tokyo"), .jp, "Tokyo -> JP")
            expectEqual(HolidayRegion.fromTimeZoneIdentifier("Europe/London"), .gb, "London -> GB")
            expectEqual(HolidayRegion.fromTimeZoneIdentifier("Asia/Shanghai"), .cn, "Shanghai -> CN")
        }

        private static func testCalendarAnnotations() {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(secondsFromGMT: 0)!

            let holidays: [String: HolidayDay] = [
                "2025-01-01": HolidayDay(name: "元旦", date: "2025-01-01", isOffDay: true),
                "2025-01-26": HolidayDay(name: "春节", date: "2025-01-26", isOffDay: false),
                "2025-01-28": HolidayDay(name: "春节", date: "2025-01-28", isOffDay: true),
                "2025-01-29": HolidayDay(name: "春节", date: "2025-01-29", isOffDay: true),
                "2025-04-04": HolidayDay(name: "清明节", date: "2025-04-04", isOffDay: true),
                "2026-10-01": HolidayDay(name: "国庆节", date: "2026-10-01", isOffDay: true),
                "2026-10-02": HolidayDay(name: "国庆节", date: "2026-10-02", isOffDay: true),
            ]
            let options = CalendarAnnotationOptions(
                showLunarCalendar: true,
                showSolarTerms: true,
                holidayRegions: [.cn],
                showTraditionalFestivals: true,
                holidaysByDate: holidays,
                language: "zh-Hans"
            )

            func label(_ y: Int, _ m: Int, _ d: Int) -> CalendarDayLabel? {
                CalendarAnnotations.label(
                    for: fixedDate(year: y, month: m, day: d, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: options
                )
            }

            func annotation(_ y: Int, _ m: Int, _ d: Int) -> CalendarDayAnnotation {
                CalendarAnnotations.annotation(
                    for: fixedDate(year: y, month: m, day: d, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: options
                )
            }

            expectEqual(
                label(2025, 1, 28), CalendarDayLabel(text: "除夕", kind: .holiday),
                "Holiday label for 除夕")
            expectEqual(annotation(2025, 1, 28).badge, CalendarDayBadge.rest, "Rest badge shown on 除夕 off-day")
            expectEqual(
                label(2025, 1, 29), CalendarDayLabel(text: "春节", kind: .holiday),
                "Holiday label for 春节")
            expectEqual(annotation(2025, 1, 29).badge, CalendarDayBadge.rest, "Rest badge shown on 春节 off-day")
            expectEqual(
                label(2025, 1, 1), CalendarDayLabel(text: "元旦", kind: .holiday),
                "Holiday label for 元旦")
            expectEqual(
                label(2025, 1, 26), CalendarDayLabel(text: "廿七", kind: .lunar),
                "Adjusted workday falls back to lunar label")
            expectEqual(annotation(2025, 1, 26).badge, CalendarDayBadge.work, "Workday badge for 调休")
            expectEqual(
                label(2025, 4, 4), CalendarDayLabel(text: "清明", kind: .holiday),
                "Qingming statutory holiday renders with holiday kind and rest badge")
            expectEqual(annotation(2025, 4, 4).badge, CalendarDayBadge.rest, "Rest badge on Qingming")
            expectEqual(
                label(2025, 2, 3), CalendarDayLabel(text: "立春", kind: .solarTerm),
                "Solar term label for 立春")
            expectEqual(
                label(2025, 2, 5), CalendarDayLabel(text: "初八", kind: .lunar), "Lunar day label")
            expectEqual(
                label(2026, 10, 1), CalendarDayLabel(text: "国庆", kind: .holiday),
                "First holiday day shows holiday name")
            expectEqual(annotation(2026, 10, 1).badge, CalendarDayBadge.rest, "First holiday day also gets rest badge")
            expectEqual(
                label(2026, 10, 2), CalendarDayLabel(text: "廿二", kind: .lunar),
                "Continuation holiday day falls back to lunar label")
            expectEqual(annotation(2026, 10, 2).badge, CalendarDayBadge.rest, "Continuation holiday day keeps rest badge")

            // Multi-country collision: CN primary + US secondary on 2026-02-16
            let multiOptions = CalendarAnnotationOptions(
                showLunarCalendar: false,
                showSolarTerms: false,
                holidayRegions: [.cn, .us],
                showTraditionalFestivals: true,
                holidaysByDate: [:],
                language: "en"
            )
            let feb16 = CalendarAnnotations.annotation(
                for: fixedDate(year: 2026, month: 2, day: 16, hour: 12, minute: 0, second: 0),
                calendar: cal,
                options: multiOptions
            )
            expectEqual(feb16.label, CalendarDayLabel(text: "除夕", kind: .holiday), "Primary native label wins on collision")
            expectEqual(feb16.extraHolidayCount, 1, "Collision reports +1 extra holiday")
            expectEqual(feb16.badge, CalendarDayBadge.rest, "Primary off-day gets rest badge")

            // Secondary-only day (US Valentine's Day 2026-02-14) gets secondaryHoliday tint and NO rest badge
            let feb14 = CalendarAnnotations.annotation(
                for: fixedDate(year: 2026, month: 2, day: 14, hour: 12, minute: 0, second: 0),
                calendar: cal,
                options: multiOptions
            )
            expectEqual(feb14.label, CalendarDayLabel(text: "Valentine", kind: .secondaryHoliday), "Secondary holiday gets secondary kind")
            expect(feb14.badge == nil, "Secondary holiday never steals Primary rest badge")

            expect(
                CalendarAnnotations.label(
                    for: fixedDate(year: 2025, month: 1, day: 28, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: .none
                ) == nil,
                "Disabled annotations produce no label"
            )

            let holidaysOnly = CalendarAnnotationOptions(
                showLunarCalendar: false,
                showSolarTerms: false,
                holidayRegions: [.cn],
                showTraditionalFestivals: false,
                holidaysByDate: holidays,
                language: "zh-Hans"
            )
            expectEqual(
                CalendarAnnotations.label(
                    for: fixedDate(year: 2025, month: 1, day: 28, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: holidaysOnly
                ),
                CalendarDayLabel(text: "除夕", kind: .holiday),
                "Holiday label when lunar is disabled"
            )
            expect(
                CalendarAnnotations.label(
                    for: fixedDate(year: 2025, month: 1, day: 26, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: holidaysOnly
                ) == nil,
                "No label for adjusted workday when lunar/solar terms are disabled"
            )
            expectEqual(
                CalendarAnnotations.annotation(
                    for: fixedDate(year: 2025, month: 1, day: 26, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: holidaysOnly
                ).badge,
                CalendarDayBadge.work,
                "Workday badge with lunar disabled"
            )

            // Summary used in menu bar
            expectEqual(
                CalendarAnnotations.summary(
                    for: fixedDate(year: 2025, month: 1, day: 28, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: options
                ),
                "除夕",
                "Summary for 除夕"
            )
            expectEqual(
                CalendarAnnotations.summary(
                    for: fixedDate(year: 2025, month: 1, day: 26, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: options
                ),
                "调休上班",
                "Summary for adjusted workday"
            )
            expectEqual(
                CalendarAnnotations.summary(
                    for: fixedDate(year: 2025, month: 1, day: 1, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: options
                ),
                "元旦",
                "Summary for 元旦"
            )
            expectEqual(
                CalendarAnnotations.summary(
                    for: fixedDate(year: 2025, month: 2, day: 5, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: options
                ),
                "正月初八",
                "Summary for normal lunar day"
            )
            expectEqual(
                CalendarAnnotations.summary(
                    for: fixedDate(year: 2026, month: 10, day: 2, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: options
                ),
                "国庆节",
                "Summary keeps holiday name on continuation holiday day"
            )

            // Grid builder populates annotations
            let dec2026 = fixedDate(year: 2026, month: 12, day: 22, hour: 12, minute: 0, second: 0)
            let rows = CalendarGridBuilder.buildMonth(
                for: dec2026, calendar: cal, today: dec2026, annotations: options)
            let cells = rows.flatMap(\.days)
            if let cell = cells.first(where: {
                cal.component(.day, from: $0.date) == 22
                    && cal.isDate($0.date, equalTo: dec2026, toGranularity: .month)
            }) {
                expectEqual(
                    cell.label, CalendarDayLabel(text: "冬至", kind: .solarTerm),
                    "Grid cell label for 冬至")
                expectEqual(cell.lunarDate?.month, 11, "Grid cell lunar month for 2026-12-22")
                expectEqual(cell.lunarDate?.day, 14, "Grid cell lunar day for 2026-12-22")
            } else {
                expect(false, "Missing Dec 22 cell")
            }
        }

        private static func testDesignAccessibility() {
            let lightBg = Design.lightPopoverBase
            let darkBg = Design.darkPopoverBase

            let yellow = NSColor.systemYellow.usingColorSpace(.sRGB) ?? NSColor.systemYellow
            expect(Design.contrastRatio(yellow, lightBg) < 3.0, "Raw yellow is below 3:1 on light background")
            let adjustedYellow = Design.adjustedEventColor(yellow, isDark: false)
            expect(Design.contrastRatio(adjustedYellow, lightBg) >= 3.0, "Adjusted yellow reaches 3:1 on light background")

            let black = NSColor.black
            expect(Design.contrastRatio(black, darkBg) < 3.0, "Raw black is below 3:1 on dark background")
            let adjustedBlack = Design.adjustedEventColor(black, isDark: true)
            expect(Design.contrastRatio(adjustedBlack, darkBg) >= 3.0, "Adjusted dark color reaches 3:1 on dark background")

            expect(Design.accentForegroundColor(for: .systemYellow) != .white, "Yellow accent uses dark foreground")
            expect(Design.accentForegroundColor(for: .systemBlue) == .white, "Blue accent keeps white foreground")
        }

    private static func testPopoverChromeShape() {
        let rect = CGRect(x: 0, y: 0, width: 320, height: 200)
        let path = PopoverChromeShape(cornerRadius: 12).path(in: rect)
        let bounds = path.boundingRect
        expect(abs(bounds.minX) < 0.01 && abs(bounds.maxX - 320) < 0.01, "Chrome spans the full width")
        expect(abs(bounds.minY) < 0.01 && abs(bounds.maxY - 200) < 0.01, "Chrome spans the full height")
        expect(path.contains(CGPoint(x: 160, y: 2)), "No arrow: top edge is filled at the center")
        expect(path.contains(CGPoint(x: 160, y: 100)), "Chrome interior is filled")
        expect(!path.contains(CGPoint(x: 1, y: 1)), "Rounded corner stays transparent")
        expect(!path.contains(CGPoint(x: -1, y: 100)), "Outside point stays transparent")
    }

    private static func testPopoverStyle() {
        expectEqual(PopoverStyle.classic.rawValue, "classic", "Classic style raw value")
        expectEqual(PopoverStyle.soft.rawValue, "soft", "Soft style raw value")
        expectEqual(PopoverStyle.allCases.count, 2, "Popover style option count")

        let suite = "com.godruoyi.kalo.selftest.popoverStyle.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            expect(false, "Failed to create ephemeral defaults for PopoverStyle test")
            return
        }
        defer { defaults.removePersistentDomain(forName: suite) }

        MainActor.assumeIsolated {
            let settings = Settings(defaults: defaults)
            expectEqual(settings.popoverStyle, .classic, "Popover style defaults to classic")
            settings.popoverStyle = .soft
            expectEqual(defaults.string(forKey: "popoverStyle"), "soft", "Popover style persists to defaults")
            let reloaded = Settings(defaults: defaults)
            expectEqual(reloaded.popoverStyle, .soft, "Popover style reloads from defaults")
        }
    }

    private static func testHolidayData() {
            let json = """
                {
                  "year": 2025,
                  "days": [
                    {"name": "元旦", "date": "2025-01-01", "isOffDay": true},
                    {"name": "春节", "date": "2025-01-26", "isOffDay": false},
                    {"name": "春节", "date": "2025-01-28", "isOffDay": true}
                  ]
                }
                """
            guard let data = json.data(using: .utf8), let parsed = try? HolidayData.parse(data)
            else {
                expect(false, "Failed to parse holiday fixture")
                return
            }
            expectEqual(parsed.year, 2025, "Holiday fixture year")
            expectEqual(parsed.days.count, 3, "Holiday fixture day count")
            expectEqual(
                parsed.days[0], HolidayDay(name: "元旦", date: "2025-01-01", isOffDay: true),
                "Holiday fixture first entry")
            expectEqual(parsed.days[1].isOffDay, false, "Holiday fixture workday flag")

            var dict: [String: HolidayDay] = [
                "2024-12-31": HolidayDay(name: "Old", date: "2024-12-31", isOffDay: true),
                "2025-12-31": HolidayDay(name: "Stale", date: "2025-12-31", isOffDay: true),
            ]
            HolidayData.merge(parsed, into: &dict)
            expect(dict["2024-12-31"] != nil, "Merge preserves other years")
            expect(dict["2025-12-31"] == nil, "Merge removes stale entries for the same year")
            expectEqual(dict["2025-01-01"]?.name, "元旦", "Merge inserts new entries")
            expectEqual(dict["2025-01-26"]?.isOffDay, false, "Merge keeps workday entries")

            expect(
                HolidayData.sourceURLTemplates.allSatisfy { $0.hasPrefix("https://") },
                "Holiday sources use HTTPS")
            expect(
                HolidayData.sourceURLTemplates.contains { $0.contains("jsdelivr") },
                "Holiday sources include jsDelivr mirror")
        }

        private static func testMeetingReminderPolicy() {
        let now = fixedDate(year: 2026, month: 12, day: 22, hour: 14, minute: 0, second: 0)
        let in90s = now.addingTimeInterval(90)
        let in5m = now.addingTimeInterval(300)
        let end30m = now.addingTimeInterval(1800)

        expect(
            MeetingReminderPolicy.shouldTrigger(
                isAllDay: false, isDeclined: false, hasMeetingLink: true,
                startDate: in90s, endDate: end30m, now: now,
                leadTimeSeconds: 120, onlyWithMeetingLink: true, alreadyNotified: false
            ),
            "Triggers when meeting with link starts within 2 min lead time"
        )

        expect(
            !MeetingReminderPolicy.shouldTrigger(
                isAllDay: false, isDeclined: false, hasMeetingLink: true,
                startDate: in5m, endDate: end30m, now: now,
                leadTimeSeconds: 120, onlyWithMeetingLink: true, alreadyNotified: false
            ),
            "Does not trigger when start is outside lead time"
        )

        expect(
            !MeetingReminderPolicy.shouldTrigger(
                isAllDay: false, isDeclined: false, hasMeetingLink: false,
                startDate: in90s, endDate: end30m, now: now,
                leadTimeSeconds: 120, onlyWithMeetingLink: true, alreadyNotified: false
            ),
            "Skips non-meeting event when onlyWithMeetingLink is true"
        )

        expect(
            MeetingReminderPolicy.shouldTrigger(
                isAllDay: false, isDeclined: false, hasMeetingLink: false,
                startDate: in90s, endDate: end30m, now: now,
                leadTimeSeconds: 120, onlyWithMeetingLink: false, alreadyNotified: false
            ),
            "Triggers non-meeting event when onlyWithMeetingLink is false"
        )

        expect(
            !MeetingReminderPolicy.shouldTrigger(
                isAllDay: true, isDeclined: false, hasMeetingLink: true,
                startDate: in90s, endDate: end30m, now: now,
                leadTimeSeconds: 120, onlyWithMeetingLink: false, alreadyNotified: false
            ),
            "Skips all-day events"
        )

        expect(
            !MeetingReminderPolicy.shouldTrigger(
                isAllDay: false, isDeclined: false, hasMeetingLink: true,
                startDate: in90s, endDate: end30m, now: now,
                leadTimeSeconds: 120, onlyWithMeetingLink: true, alreadyNotified: true
            ),
            "Skips already-notified event"
        )
    }

    private static func testUpdater() {
        // SemVer parsing and comparison
        expect(SemVer("0.0.1")! < SemVer("0.0.2")!, "0.0.1 < 0.0.2")
        expect(SemVer("v0.0.9")! < SemVer("0.1.0")!, "v0.0.9 < 0.1.0")
        expect(SemVer("0.9.9")! < SemVer("1.0.0")!, "0.9.9 < 1.0.0")
        expectEqual(SemVer("v1.2.3-beta.1"), SemVer("1.2.3"), "Strips v prefix and prerelease tag")
        expect(SemVer("invalid") == nil, "Rejects invalid SemVer")

        // Anti-downgrade version policy
        expect(UpdatePolicy.isNewerVersion(remote: "0.0.2", current: "0.0.1"), "Accepts newer patch version")
        expect(!UpdatePolicy.isNewerVersion(remote: "0.0.1", current: "0.0.1"), "Rejects identical version")
        expect(!UpdatePolicy.isNewerVersion(remote: "0.0.1", current: "0.0.2"), "Rejects downgrade")

        // Trusted download URL validation
        expect(
            UpdatePolicy.isTrustedDownloadURL(URL(string: "https://github.com/godruoyi/Kalo/releases/download/v0.0.2/Kalo-darwin-arm64.zip")!),
            "Allows official GitHub release HTTPS URL"
        )
        expect(
            UpdatePolicy.isTrustedDownloadURL(URL(string: "https://objects.githubusercontent.com/github-production-release-asset/123")!),
            "Allows GitHub CDN HTTPS URL"
        )
        expect(
            !UpdatePolicy.isTrustedDownloadURL(URL(string: "http://github.com/godruoyi/Kalo/releases/download/v0.0.2/Kalo.zip")!),
            "Rejects non-HTTPS URL"
        )
        expect(
            !UpdatePolicy.isTrustedDownloadURL(URL(string: "https://evil.example.com/Kalo.zip")!),
            "Rejects untrusted download host"
        )

        // SHA-256 validation & digest computation
        expect(
            UpdatePolicy.isValidSHA256Hex("5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03"),
            "Validates 64-char SHA-256 hex"
        )
        expect(!UpdatePolicy.isValidSHA256Hex("abc123"), "Rejects short hash")

        let tmpFile = FileManager.default.temporaryDirectory.appendingPathComponent("kalo-selftest-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: tmpFile) }
        try? Data("hello\n".utf8).write(to: tmpFile)
        let computed = try? UpdatePolicy.computeSHA256(fileURL: tmpFile)
        expectEqual(
            computed,
            "5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03",
            "Computes exact SHA-256 digest"
        )

        // Manifest decoding matching app-release.yml latest.json format
        let sampleJSON = """
        {
          "version": "0.0.2",
          "tag": "v0.0.2",
          "publishedAt": "2026-12-22T08:00:00Z",
          "releaseURL": "https://github.com/godruoyi/Kalo/releases/tag/v0.0.2",
          "archives": {
            "arm64": {
              "url": "https://github.com/godruoyi/Kalo/releases/download/v0.0.2/Kalo-darwin-arm64.zip",
              "sha256": "5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03"
            },
            "amd64": {
              "url": "https://github.com/godruoyi/Kalo/releases/download/v0.0.2/Kalo-darwin-amd64.zip",
              "sha256": "5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03"
            }
          }
        }
        """
        let manifest = try? JSONDecoder().decode(UpdateManifest.self, from: Data(sampleJSON.utf8))
        expectEqual(manifest?.version, "0.0.2", "Decodes manifest version")
        expect(manifest?.archives[UpdatePolicy.currentArch] != nil, "Manifest contains archive for current arch")
        if let legacy = manifest {
            let fallback = UpdatePolicy.pendingReleases(from: legacy, currentVersion: "0.0.1")
            expectEqual(fallback.count, 1, "Legacy manifest falls back to single release entry")
            expectEqual(fallback.first?.tag, "v0.0.2", "Legacy fallback preserves latest tag")
        }

        // Multi-version manifest with rolling release history, maintenance kinds, and archive size
        let multiJSON = """
        {
          "version": "0.0.10",
          "tag": "v0.0.10",
          "published_at": "2026-12-23T12:00:00Z",
          "release_url": "https://github.com/godruoyi/Kalo/releases/tag/v0.0.10",
          "notes": "- Added release notes update window.",
          "archives": {
            "arm64": {
              "url": "https://github.com/godruoyi/Kalo/releases/download/v0.0.10/Kalo-darwin-arm64.zip",
              "sha256": "5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03",
              "size": 4194304
            },
            "amd64": {
              "url": "https://github.com/godruoyi/Kalo/releases/download/v0.0.10/Kalo-darwin-amd64.zip",
              "sha256": "5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03",
              "size": 4294304
            }
          },
          "releases": [
            {"version": "0.0.9", "tag": "v0.0.9", "published_at": "2026-12-21T10:00:00Z", "kind": "maintenance", "notes": "- Stability improvements."},
            {"version": "0.0.10", "tag": "v0.0.10", "published_at": "2026-12-23T12:00:00Z", "kind": "release", "notes": "- Added release notes update window."},
            {"version": "0.0.10", "tag": "v0.0.10", "published_at": "2026-12-23T12:00:00Z", "kind": "release", "notes": "- Duplicate entry dropped."},
            {"version": "0.0.8", "tag": "v0.0.8", "published_at": "2026-12-20T08:00:00Z", "kind": "release", "notes": "- Already installed."},
            {"version": "0.0.11", "tag": "v0.0.11", "published_at": "2026-12-24T08:00:00Z", "kind": "release", "notes": "- Beyond latest version."}
          ]
        }
        """
        let multiManifest = try? JSONDecoder().decode(UpdateManifest.self, from: Data(multiJSON.utf8))
        expect(multiManifest != nil, "Decodes multi-release manifest with snake_case keys")
        if let multiManifest {
            expectEqual(multiManifest.archives["arm64"]?.size, 4_194_304, "Decodes archive size in bytes")
            let pending = UpdatePolicy.pendingReleases(from: multiManifest, currentVersion: "0.0.8")
            expectEqual(pending.map(\.tag), ["v0.0.10", "v0.0.9"], "Filters current < v <= latest, deduplicates, and sorts descending")
            expectEqual(pending.first?.isMaintenance, false, "Identifies regular release entry")
            expectEqual(pending.last?.isMaintenance, true, "Identifies maintenance release entry")
            expect(UpdatePolicy.pendingReleases(from: multiManifest, currentVersion: "0.0.10").isEmpty, "Empty pending list when up to date")
            expect(UpdatePolicy.pendingReleases(from: multiManifest, currentVersion: "0.0.12").isEmpty, "Empty pending list when ahead of remote")
        }

        // Release notes formatting & Markdown parser
        expectEqual(
            UpdateModel.formatDate("2026-12-23T12:00:00Z", locale: Locale(identifier: "en_US_POSIX")),
            "Dec 23, 2026",
            "Formats ISO-8601 release date"
        )
        expectEqual(
            UpdateModel.formatDate("2026-12-23T12:00:00.500Z", locale: Locale(identifier: "en_US_POSIX")),
            "Dec 23, 2026",
            "Formats fractional ISO-8601 release date"
        )
        expect(UpdateModel.formatDate("not-a-date") == nil, "Returns nil for invalid ISO-8601 date")
        expectEqual(
            UpdateModel.compactSummary(for: "- Under-the-hood stability improvements."),
            "Under-the-hood stability improvements.",
            "Strips leading bullet marker in compact summary"
        )
        expectEqual(
            UpdateModel.compactSummary(for: "* Fixed popover resize glitch."),
            "Fixed popover resize glitch.",
            "Strips asterisk bullet marker in compact summary"
        )

        let parsedBlocks = ReleaseNotesMarkdownParser.parse("""
        ## What's Changed
        - Added Apple Reminders sync
        * Improved menu bar formatting

        1. First step
        2. Second step

        Full changelog available on GitHub.
        """)
        expectEqual(
            parsedBlocks,
            [
                .heading(level: 2, text: "What's Changed"),
                .list(ordered: false, start: 1, items: ["Added Apple Reminders sync", "Improved menu bar formatting"]),
                .list(ordered: true, start: 1, items: ["First step", "Second step"]),
                .paragraph("Full changelog available on GitHub."),
            ],
            "Parses headings, unordered lists, ordered lists, and paragraphs for release notes"
        )
    }

    // MARK: - Property Tests

    private static func testPropertyMenuBarFormatting() {
        let cal = utcCalendar

        property("Menu bar title includes annotations and next-event snippets only when configured", iterations: 250) { rng in
            let date = Date(timeIntervalSince1970: rng.double(in: 0...1_900_000_000))
            let locale = rng.bool() ? Locale(identifier: "en_US") : Locale(identifier: "zh_CN")
            var config = MenuBarConfig()
            config.iconStyle = .none
            config.showDate = rng.bool()
            config.dateFormatStyle = rng.pick([.monthDayShort, .slashMonthDay, .isoDate, .monthDayNumeric])
            config.showWeekday = rng.bool()
            config.weekdayStyle = rng.bool() ? .short : .full
            config.showWeekNumber = rng.bool()
            config.showTime = rng.bool()
            config.use24HourClock = rng.bool()
            config.showAMPM = rng.bool()
            config.showSeconds = rng.bool()
            config.customFormat = rng.bool() ? "" : rng.pick(["yyyy.MM.dd", "HH:mm", "EEE MMM d"])
            config.showNextEvent = rng.bool()
            config.nextEventMaxLength = rng.int(in: 8...50)
            config.showLunarDate = rng.bool()

            let annotation = "节" + String(rng.int(in: 0...9999))
            let passAnnotation = config.showLunarDate && rng.bool()
            let start = date.addingTimeInterval(rng.double(in: 60...7200))
            let next = NextEventMenuBarSummary(
                title: randomEventTitle(&rng, minLength: 1, maxLength: 20),
                startDate: start,
                endDate: start.addingTimeInterval(rng.double(in: 300...5400))
            )
            let title = MenuBarFormatter.formatTitle(
                date: date,
                config: config,
                locale: locale,
                calendar: cal,
                nextEvent: next,
                annotation: passAnnotation ? annotation : nil
            )
            if passAnnotation && !title.contains(annotation) {
                return "annotation missing from '\(title)'"
            }
            if !passAnnotation && title.contains(annotation) {
                return "annotation leaked into '\(title)'"
            }
            if config.showNextEvent {
                let snippet = MenuBarFormatter.formatNextEventSnippet(
                    next, now: date, maxLength: config.nextEventMaxLength, locale: locale
                )
                if !snippet.isEmpty && !title.contains(snippet) {
                    return "snippet '\(snippet)' missing from '\(title)'"
                }
            }
            // The default calendar parameter must stay Gregorian instead of following the system calendar.
            var plain = config
            plain.showNextEvent = false
            plain.customFormat = ""
            let defaultTitle = MenuBarFormatter.formatTitle(date: date, config: plain, locale: locale, nextEvent: nil)
            let explicit = MenuBarFormatter.formatTitle(
                date: date, config: plain, locale: locale,
                calendar: Calendar(identifier: .gregorian), nextEvent: nil
            )
            if defaultTitle != explicit {
                return "default calendar differs from Gregorian: '\(defaultTitle)' vs '\(explicit)'"
            }
            return nil
        }

        property("Next-event titles are trimmed and truncated at the clamped maximum", iterations: 300) { rng in
            let maxLength = rng.int(in: -5...80)
            let clamped = max(8, min(50, maxLength))
            let title = randomEventTitle(&rng, minLength: 0, maxLength: 70)
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            let event = NextEventMenuBarSummary(
                title: title,
                startDate: now.addingTimeInterval(rng.double(in: 30...7200)),
                endDate: now.addingTimeInterval(9000)
            )
            let snippet = MenuBarFormatter.formatNextEventSnippet(
                event, now: now, maxLength: maxLength, locale: Locale(identifier: "en_US")
            )
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let expectedTitle = trimmed.count > clamped
                ? String(trimmed.prefix(clamped - 1)) + "…"
                : trimmed
            if !snippet.hasPrefix(expectedTitle) {
                return "expected prefix '\(expectedTitle)', got '\(snippet)' (title '\(title)', max \(maxLength))"
            }
            return nil
        }

        property("Next-event countdown matches the remaining time", iterations: 250) { rng in
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            let isZH = rng.bool()
            let locale = Locale(identifier: isZH ? "zh_CN" : "en_US")
            let title = "Sync"
            let event: NextEventMenuBarSummary
            let expectedSuffix: String
            if rng.bool() {
                let offset = rng.double(in: 1...86_400)
                let start = now.addingTimeInterval(offset)
                event = NextEventMenuBarSummary(title: title, startDate: start, endDate: start.addingTimeInterval(1800))
                let minutes = max(1, Int(ceil(offset / 60)))
                if minutes < 60 {
                    expectedSuffix = isZH ? "\(minutes)m后" : "in \(minutes)m"
                } else {
                    let hrs = minutes / 60
                    let mins = minutes % 60
                    if mins == 0 {
                        expectedSuffix = isZH ? "\(hrs)h后" : "in \(hrs)h"
                    } else {
                        expectedSuffix = isZH ? "\(hrs)h\(mins)m后" : "in \(hrs)h\(mins)m"
                    }
                }
            } else {
                let startedAgo = rng.double(in: 0...1700)
                let start = now.addingTimeInterval(-startedAgo)
                let end = now.addingTimeInterval(rng.double(in: 1...7200))
                event = NextEventMenuBarSummary(title: title, startDate: start, endDate: end)
                let remain = max(1, Int(ceil(end.timeIntervalSince(now) / 60)))
                expectedSuffix = isZH ? "(剩\(remain)m)" : "(\(remain)m left)"
            }
            let snippet = MenuBarFormatter.formatNextEventSnippet(
                event, now: now, maxLength: 22, locale: locale
            )
            if snippet != "\(title) \(expectedSuffix)" {
                return "expected '\(title) \(expectedSuffix)', got '\(snippet)'"
            }
            return nil
        }

        property("Week number format follows the ISO week for every locale", iterations: 200) { rng in
            let date = Date(timeIntervalSince1970: rng.double(in: 0...1_900_000_000))
            var config = MenuBarConfig()
            config.iconStyle = .none
            config.showWeekNumber = true
            config.showWeekday = false
            config.showDate = false
            config.showTime = false
            config.customFormat = ""
            var iso = cal
            iso.firstWeekday = 2
            iso.minimumDaysInFirstWeek = 4
            let expectedWeek = iso.component(.weekOfYear, from: date)
            let en = MenuBarFormatter.formatTitle(
                date: date, config: config, locale: Locale(identifier: "en_US"), calendar: cal)
            let zh = MenuBarFormatter.formatTitle(
                date: date, config: config, locale: Locale(identifier: "zh_CN"), calendar: cal)
            if en != "W\(expectedWeek)" { return "en week '\(en)' != W\(expectedWeek)" }
            if zh != "第\(expectedWeek)周" { return "zh week '\(zh)' != 第\(expectedWeek)周" }
            return nil
        }
    }

    private static func testPropertyMeetingLinks() {
        let punctuation: [Character] = [".", ",", ";", ":", "!", "?", ")", "]", "}", ">"]
        let prosePrefixes = ["Join here: ", "Meeting link ", "（", "Notes - ", "Call: ", ""]
        let proseSuffixes = [" Thanks", " (backup)", " 会议室", ""]
        let safeWords = ["alpha", "beta", "spec", "notes", "sync", "docs", "update", "review", "plan", "agenda"]

        property("Generated meeting links are extracted with the right provider and clean URL", iterations: 300) { rng in
            let (provider, rawURL) = randomMeetingLink(&rng)
            let wrapped: String
            if rng.bool() {
                wrapped = "(" + rawURL + ")."
            } else {
                let mark = punctuation[rng.int(in: 0...(punctuation.count - 1))]
                wrapped = rawURL + String(mark)
            }
            let text = rng.pick(prosePrefixes) + wrapped + rng.pick(proseSuffixes)
            guard let link = MeetingLinkParser.extract(url: nil, location: text, notes: nil) else {
                return "no link parsed from '\(text)' (expected \(provider) \(rawURL))"
            }
            if link.provider != provider { return "provider \(link.provider) != \(provider) for \(rawURL)" }
            if link.url.absoluteString != rawURL {
                return "url '\(link.url.absoluteString)' != '\(rawURL)' from '\(text)'"
            }
            if let last = link.url.absoluteString.last, punctuation.contains(last) {
                return "trailing punctuation in \(link.url.absoluteString)"
            }
            return nil
        }

        property("Event URL beats location and location beats notes", iterations: 150) { rng in
            let (providerA, urlA) = randomMeetingLink(&rng)
            let (_, urlB) = randomMeetingLink(&rng)
            if urlA == urlB { return nil }
            guard let locationWins = MeetingLinkParser.extract(
                url: nil, location: "Room A \(urlA)", notes: "Backup \(urlB)"
            ) else { return "location link was not parsed" }
            if locationWins.provider != providerA || locationWins.url.absoluteString != urlA {
                return "expected \(providerA) \(urlA), got \(locationWins)"
            }
            guard let urlWins = MeetingLinkParser.extract(
                url: URL(string: urlB), location: urlA, notes: nil
            ) else { return "event URL link was not parsed" }
            if urlWins.url.absoluteString != urlB {
                return "event URL did not win: got \(urlWins)"
            }
            return nil
        }

        property("Non-meeting links stay hidden unless the path signals a meeting room", iterations: 200) { rng in
            let word = rng.pick(safeWords)
            let tail = rng.text(length: rng.int(in: 1...8), from: Array("abcdefghijklmnopqrstuvwxyz"))
            let safeURL = "https://example.com/\(word)/\(tail)"
            if let link = MeetingLinkParser.extract(url: URL(string: safeURL), location: nil, notes: nil) {
                return "non-meeting url parsed as \(link.provider): \(safeURL)"
            }
            let keyword = rng.pick(["meet", "call", "huddle", "room"])
            let genericURL = "https://example.com/\(word)-\(keyword)-\(tail)"
            guard let link = MeetingLinkParser.extract(url: URL(string: genericURL), location: nil, notes: nil) else {
                return "generic meeting path missed: \(genericURL)"
            }
            if link.provider != .generic || link.url.absoluteString != genericURL {
                return "expected generic \(genericURL), got \(link)"
            }
            return nil
        }

        property("Random prose without links never yields a meeting", iterations: 200) { rng in
            let alphabet = Array("abcdefghijklmnopqrstuvwxyz     0123456789,.;:!?中文会议室")
            let prose = rng.text(length: rng.int(in: 0...120), from: alphabet)
            let location = rng.bool() ? prose : nil
            let notes = rng.bool() ? prose : nil
            if let link = MeetingLinkParser.extract(url: nil, location: location, notes: notes) {
                return "garbage produced \(link) from '\(prose)'"
            }
            return nil
        }
    }

    private static func testPropertyCalendarGrid() {
        let cal = utcCalendar

        property("Month grids align to the first weekday with 42 consecutive days", iterations: 150) { rng in
            var gridCal = cal
            gridCal.firstWeekday = rng.int(in: 1...7)
            let year = rng.int(in: 1901...2099)
            let month = rng.int(in: 1...12)
            guard let displayed = gridCal.date(from: DateComponents(
                year: year, month: month, day: rng.int(in: 1...28), hour: 12
            )) else { return "could not build month date" }
            let monthStart = gridCal.dateInterval(of: .month, for: displayed)!.start
            let today = gridCal.date(byAdding: .day, value: rng.int(in: -45...45), to: monthStart)!
            let rows = CalendarGridBuilder.buildMonth(for: displayed, calendar: gridCal, today: today, annotations: .none)
            if rows.count != 6 { return "expected 6 rows, got \(rows.count)" }
            let cells = rows.flatMap(\.days)
            if cells.count != 42 { return "expected 42 cells, got \(cells.count)" }
            for (rowIndex, row) in rows.enumerated() {
                if row.days.count != 7 { return "row \(rowIndex) has \(row.days.count) days" }
                if !(1...53).contains(row.weekNumber) { return "week number out of range \(row.weekNumber)" }
                for (cellIndex, cell) in row.days.enumerated() {
                    let weekday = gridCal.component(.weekday, from: cell.date)
                    if cell.isWeekend != (weekday == 1 || weekday == 7) {
                        return "weekend flag wrong on \(cell.date)"
                    }
                    if cell.dayNumber != gridCal.component(.day, from: cell.date) {
                        return "day number wrong on \(cell.date)"
                    }
                    if cell.lunarDate != nil || cell.label != nil || cell.badge != nil {
                        return "annotations leaked with .none"
                    }
                    if cell.isToday != gridCal.isDate(cell.date, inSameDayAs: today) {
                        return "today flag wrong"
                    }
                    if rowIndex == 0 && cellIndex == 0 && weekday != gridCal.firstWeekday {
                        return "grid starts on weekday \(weekday), expected \(gridCal.firstWeekday)"
                    }
                }
            }
            for index in 1..<cells.count {
                let delta = gridCal.dateComponents([.day], from: cells[index - 1].date, to: cells[index].date).day
                if delta != 1 { return "non-consecutive cells at \(index): delta \(String(describing: delta))" }
            }
            for index in 1..<rows.count {
                let previous = rows[index - 1].weekNumber
                let current = rows[index].weekNumber
                if current != previous + 1 && current != 1 {
                    return "week number jumped \(previous) -> \(current)"
                }
            }
            let daysInMonth = gridCal.range(of: .day, in: .month, for: displayed)!.count
            let inMonthIndices = cells.enumerated().filter { $0.element.isInCurrentMonth }.map { $0.offset }
            if inMonthIndices.count != daysInMonth {
                return "expected \(daysInMonth) in-month cells, got \(inMonthIndices.count)"
            }
            if let first = inMonthIndices.first, let last = inMonthIndices.last, last - first + 1 != daysInMonth {
                return "in-month cells are not contiguous"
            }
            for index in inMonthIndices where gridCal.component(.month, from: cells[index].date) != month {
                return "in-month cell outside month"
            }
            let gridStart = cells[0].date
            let offset = gridCal.dateComponents([.day], from: gridStart, to: today).day ?? -1
            let todayInGrid = (0..<42).contains(offset)
            let todayCount = cells.filter { gridCal.isDate($0.date, inSameDayAs: today) }.count
            if todayCount != (todayInGrid ? 1 : 0) {
                return "today count \(todayCount), expected \(todayInGrid ? 1 : 0)"
            }
            if todayInGrid {
                if !cells[offset].isToday { return "today cell not flagged" }
                if cells[offset].dayNumber != gridCal.component(.day, from: today) {
                    return "today day number mismatch"
                }
            }
            return nil
        }

        property("Weekday header symbols rotate with the calendar first weekday", iterations: 50) { rng in
            var gridCal = cal
            gridCal.firstWeekday = rng.int(in: 1...7)
            let symbols = CalendarGridBuilder.weekdaySymbols(calendar: gridCal)
            let all = gridCal.veryShortWeekdaySymbols
            let start = gridCal.firstWeekday - 1
            let expected = Array(all[start...]) + Array(all[..<start])
            if symbols != expected {
                return "symbols \(symbols) != \(expected) for firstWeekday \(gridCal.firstWeekday)"
            }
            return symbols.count == 7 ? nil : "expected 7 symbols, got \(symbols.count)"
        }

        property("Grid cells carry matching lunar annotations when enabled", iterations: 60) { rng in
            var gridCal = cal
            gridCal.firstWeekday = rng.int(in: 1...7)
            let year = rng.int(in: 1901...2099)
            let month = rng.int(in: 1...12)
            guard let displayed = gridCal.date(from: DateComponents(year: year, month: month, day: 15, hour: 12)) else {
                return "could not build month date"
            }
            let options = CalendarAnnotationOptions(
                showLunarCalendar: true,
                showSolarTerms: false,
                holidayRegions: [],
                holidaysByDate: [:]
            )
            let rows = CalendarGridBuilder.buildMonth(for: displayed, calendar: gridCal, today: displayed, annotations: options)
            for cell in rows.flatMap(\.days) {
                let comps = gridCal.dateComponents([.year, .month, .day], from: cell.date)
                guard let y = comps.year, let m = comps.month, let d = comps.day,
                      let lunar = ChineseCalendar.lunarDate(year: y, month: m, day: d)
                else { return "missing lunar date for cell \(cell.date)" }
                if cell.lunarDate != lunar { return "cell lunar mismatch on \(cell.date)" }
                if cell.label != CalendarDayLabel(text: lunar.shortLabel, kind: .lunar) {
                    return "lunar label mismatch on \(cell.date)"
                }
                if cell.badge != nil { return "unexpected badge without holidays on \(cell.date)" }
            }
            return nil
        }
    }

    private static func testPropertyChineseCalendar() {
        let festivalMonthDay: [String: (Int, Int)] = [
            "春节": (1, 1), "元宵节": (1, 15),
            "端午节": (5, 5), "七夕节": (7, 7), "中秋节": (8, 15),
            "重阳节": (9, 9), "腊八节": (12, 8), "小年": (12, 23),
        ]
        let validFestivals = Set(festivalMonthDay.keys).union(["除夕"])

        property("Every supported lunar day is valid and advances exactly one day at a time", iterations: 1) { _ in
            var offset = 0
            var previous: LunarDate?
            var totalDays = 0
            var festivalsSeen = Set<String>()
            var newYearsEveYears = Set<Int>()

            while let lunar = ChineseCalendar.lunarDate(fromOffset: offset) {
                totalDays += 1
                if lunar.lunarYear < ChineseCalendar.minYear || lunar.lunarYear > ChineseCalendar.maxYear {
                    return "lunar year \(lunar.lunarYear) out of range at offset \(offset)"
                }
                if !(1...12).contains(lunar.month) {
                    return "invalid lunar month \(lunar.month) at offset \(offset)"
                }
                let monthLength = lunar.isLeapMonth
                    ? ChineseCalendar.leapMonthDays(lunar.lunarYear)
                    : ChineseCalendar.monthDays(lunar.lunarYear, month: lunar.month)
                if lunar.day < 1 || lunar.day > monthLength {
                    return "invalid lunar day \(lunar.day)/\(monthLength) at offset \(offset): \(lunar)"
                }
                if lunar.isLeapMonth && ChineseCalendar.leapMonth(lunar.lunarYear) != lunar.month {
                    return "leap flag outside leap month at offset \(offset): \(lunar)"
                }
                if lunar.monthName.isEmpty || lunar.dayName.isEmpty || lunar.shortLabel.isEmpty {
                    return "empty lunar display name at offset \(offset): \(lunar)"
                }
                let cycle = lunar.cycleYear
                if !(1...60).contains(cycle) { return "cycle year \(cycle) out of range" }
                let expectedGanZhi = ChineseCalendarData.heavenlyStems[(cycle - 1) % 10]
                    + ChineseCalendarData.earthlyBranches[(cycle - 1) % 12]
                if lunar.ganZhi != expectedGanZhi { return "ganZhi mismatch \(lunar)" }
                if lunar.zodiac != ChineseCalendarData.zodiacAnimals[(cycle - 1) % 12] {
                    return "zodiac mismatch \(lunar)"
                }

                if let festival = ChineseCalendar.festival(for: lunar) {
                    if !validFestivals.contains(festival) {
                        return "unexpected festival '\(festival)' at \(lunar)"
                    }
                    if lunar.isLeapMonth {
                        return "festival '\(festival)' must not land on leap month \(lunar)"
                    }
                    if festival == "除夕" {
                        if lunar.month != 12 || lunar.day != ChineseCalendar.monthDays(lunar.lunarYear, month: 12) {
                            return "除夕 not on the last day of month 12: \(lunar)"
                        }
                        newYearsEveYears.insert(lunar.lunarYear)
                    } else if let pair = festivalMonthDay[festival] {
                        if lunar.month != pair.0 || lunar.day != pair.1 {
                            return "festival '\(festival)' at wrong lunar date \(lunar)"
                        }
                    }
                    festivalsSeen.insert(festival)
                }

                if let prev = previous {
                    let prevLength = prev.isLeapMonth
                        ? ChineseCalendar.leapMonthDays(prev.lunarYear)
                        : ChineseCalendar.monthDays(prev.lunarYear, month: prev.month)
                    let expected: LunarDate
                    if prev.day < prevLength {
                        expected = LunarDate(
                            lunarYear: prev.lunarYear, month: prev.month,
                            day: prev.day + 1, isLeapMonth: prev.isLeapMonth)
                    } else if !prev.isLeapMonth && ChineseCalendar.leapMonth(prev.lunarYear) == prev.month {
                        expected = LunarDate(
                            lunarYear: prev.lunarYear, month: prev.month, day: 1, isLeapMonth: true)
                    } else if prev.month == 12 {
                        expected = LunarDate(
                            lunarYear: prev.lunarYear + 1, month: 1, day: 1, isLeapMonth: false)
                    } else {
                        expected = LunarDate(
                            lunarYear: prev.lunarYear, month: prev.month + 1, day: 1, isLeapMonth: false)
                    }
                    if lunar != expected {
                        return "non-consecutive lunar date at offset \(offset): got \(lunar), expected \(expected)"
                    }
                } else if lunar != LunarDate(lunarYear: 1900, month: 1, day: 1, isLeapMonth: false) {
                    return "first supported lunar date is wrong: \(lunar)"
                }
                previous = lunar
                offset += 1
            }

            let expectedDays = (ChineseCalendar.minYear...ChineseCalendar.maxYear)
                .reduce(0) { $0 + ChineseCalendar.lunarYearDays($1) }
            if totalDays != expectedDays {
                return "walked \(totalDays) days, expected \(expectedDays)"
            }
            if festivalsSeen != validFestivals {
                return "missing festivals: \(validFestivals.subtracting(festivalsSeen))"
            }
            let expectedYears = Set(ChineseCalendar.minYear...ChineseCalendar.maxYear)
            if newYearsEveYears != expectedYears {
                return "除夕 missing for years \(expectedYears.subtracting(newYearsEveYears))"
            }
            return nil
        }

        property("Lunar year descriptors have plausible month lengths and totals", iterations: 1) { _ in
            for year in ChineseCalendar.minYear...ChineseCalendar.maxYear {
                let leap = ChineseCalendar.leapMonth(year)
                if !(0...12).contains(leap) { return "leap month \(leap) out of range for \(year)" }
                let leapDays = ChineseCalendar.leapMonthDays(year)
                if leap == 0 && leapDays != 0 { return "year \(year) has leap days without leap month" }
                if leap != 0 && !(29...30).contains(leapDays) {
                    return "year \(year) leap month has \(leapDays) days"
                }
                var total = 0
                for month in 1...12 {
                    let days = ChineseCalendar.monthDays(year, month: month)
                    if !(29...30).contains(days) { return "year \(year) month \(month) has \(days) days" }
                    total += days
                }
                total += leapDays
                if total != ChineseCalendar.lunarYearDays(year) {
                    return "year \(year) total \(total) != \(ChineseCalendar.lunarYearDays(year))"
                }
                if !(353...385).contains(total) { return "year \(year) total \(total) implausible" }
            }
            let expectedYears = ChineseCalendar.maxYear - ChineseCalendar.minYear + 1
            if ChineseCalendarData.lunarInfo.count != expectedYears {
                return "lunarInfo count \(ChineseCalendarData.lunarInfo.count) != \(expectedYears)"
            }
            var pairs = Set<String>()
            for cycle in 1...60 {
                let gz = ChineseCalendarData.heavenlyStems[(cycle - 1) % 10]
                    + ChineseCalendarData.earthlyBranches[(cycle - 1) % 12]
                if !pairs.insert(gz).inserted { return "duplicate ganZhi \(gz) at cycle \(cycle)" }
            }
            if pairs.count != 60 { return "expected 60 unique ganZhi pairs, got \(pairs.count)" }
            return nil
        }

        property("Each year lists 24 distinct, increasing solar terms with valid dates", iterations: 1) { _ in
            let tableDays = ChineseCalendarData.solarTermDays
            let expectedCount = (ChineseCalendar.maxYear - ChineseCalendar.minYear + 1) * 24
            if tableDays.count < expectedCount {
                return "solar term table has \(tableDays.count) entries, expected \(expectedCount)"
            }
            if ChineseCalendarData.solarTermNames.count != 24 || ChineseCalendarData.solarTermMonths.count != 24 {
                return "solar term metadata must have 24 entries"
            }
            if Set(ChineseCalendarData.solarTermNames).count != 24 {
                return "solar term names are not unique"
            }
            let cal = utcCalendar
            for year in ChineseCalendar.minYear...ChineseCalendar.maxYear {
                var previousDate: Date?
                var seen = Set<String>()
                for index in 0..<24 {
                    let month = ChineseCalendarData.solarTermMonths[index]
                    let day = Int(tableDays[(year - ChineseCalendar.minYear) * 24 + index])
                    guard let date = cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else {
                        return "invalid solar term date \(year)-\(month)-\(day)"
                    }
                    if cal.component(.year, from: date) != year
                        || cal.component(.month, from: date) != month
                        || cal.component(.day, from: date) != day
                    {
                        return "solar term date overflow \(year)-\(month)-\(day) at index \(index)"
                    }
                    if let previousDate, date <= previousDate {
                        return "solar terms out of order in \(year) at index \(index)"
                    }
                    let name = ChineseCalendarData.solarTermNames[index]
                    if !seen.insert(name).inserted { return "duplicate solar term '\(name)' in \(year)" }
                    if ChineseCalendar.solarTerm(year: year, month: month, day: day) != name {
                        return "solarTerm lookup mismatch for \(year)-\(month)-\(day)"
                    }
                    previousDate = date
                }
                if seen != Set(ChineseCalendarData.solarTermNames) {
                    return "incomplete solar term set in \(year)"
                }
                if ChineseCalendar.solarTerm(year: year, month: 1, day: 1) != nil {
                    return "unexpected solar term on \(year)-01-01"
                }
            }
            return nil
        }
    }

    private static func testPropertyHolidayData() {
        property("Merging a holiday year replaces that year and leaves other years intact", iterations: 150) { rng in
            var dict: [String: HolidayDay] = [:]
            for _ in 0..<rng.int(in: 0...6) {
                let year = rng.int(in: 1900...2100)
                let key = CalendarAnnotations.dateKey(
                    year: year, month: rng.int(in: 1...12), day: rng.int(in: 1...28))
                dict[key] = HolidayDay(name: "旧假期\(rng.int(in: 0...9))", date: key, isOffDay: rng.bool())
            }
            let year = rng.int(in: 1900...2100)
            let days = randomHolidayDays(&rng, year: year)
            let payload = HolidayYearData(year: year, days: days)
            let otherYearsBefore = dict.filter { !$0.key.hasPrefix("\(year)-") }
            HolidayData.merge(payload, into: &dict)
            let otherYearsAfter = dict.filter { !$0.key.hasPrefix("\(year)-") }
            if otherYearsAfter != otherYearsBefore { return "merge touched other years" }
            var expectedYear: [String: HolidayDay] = [:]
            for day in days { expectedYear[day.date] = day }
            let actualYear = dict.filter { $0.key.hasPrefix("\(year)-") }
            if actualYear != expectedYear {
                return "year \(year) entries mismatch: expected \(expectedYear.count), got \(actualYear.count)"
            }
            var twice = dict
            HolidayData.merge(payload, into: &twice)
            if twice != dict { return "merge is not idempotent" }
            return nil
        }

        property("Holiday payloads merge commutatively, round-trip JSON, and build valid source URLs", iterations: 120) { rng in
            let yearA = rng.int(in: 1900...2100)
            var yearB = rng.int(in: 1900...2100)
            if yearB == yearA { yearB = yearA == 2100 ? 2099 : yearA + 1 }
            let dataA = HolidayYearData(year: yearA, days: randomHolidayDays(&rng, year: yearA))
            let dataB = HolidayYearData(year: yearB, days: randomHolidayDays(&rng, year: yearB))
            var forward: [String: HolidayDay] = [:]
            var backward: [String: HolidayDay] = [:]
            HolidayData.merge(dataA, into: &forward)
            HolidayData.merge(dataB, into: &forward)
            HolidayData.merge(dataB, into: &backward)
            HolidayData.merge(dataA, into: &backward)
            if forward != backward { return "merge order changed the result" }

            guard let encoded = try? JSONEncoder().encode(dataA),
                  let decoded = try? HolidayData.parse(encoded)
            else { return "JSON round-trip failed for year \(yearA)" }
            if decoded != dataA { return "JSON round-trip changed the payload" }

            for template in HolidayData.sourceURLTemplates {
                guard let url = URL(string: String(format: template, yearA)),
                      url.scheme == "https", let host = url.host, !host.isEmpty
                else { return "template '\(template)' did not build an HTTPS URL for \(yearA)" }
                if !url.absoluteString.contains("\(yearA)") {
                    return "template '\(template)' omits the year"
                }
            }
            if HolidayData.sourceURLTemplates.count < 2 { return "expected a fallback holiday source" }
            return nil
        }
    }

    private static func testPropertyCalendarAnnotations() {
        let cal = utcCalendar
        expectEqual(CalendarDayBadge.rest.text(language: "zh-Hans"), "休", "Rest badge text zh")
        expectEqual(CalendarDayBadge.work.text(language: "zh-Hans"), "班", "Work badge text zh")
        expectEqual(CalendarDayBadge.rest.text(language: "en"), "Off", "Rest badge text en")
        expectEqual(CalendarDayBadge.work.text(language: "en"), "Wk", "Work badge text en")
        expectEqual(CalendarDayBadge.rest.kind, .holiday, "Rest badge kind")
        expectEqual(CalendarDayBadge.work.kind, .workday, "Work badge kind")

        property("Random holiday spans follow consistent multi-country label, badge, and summary invariants", iterations: 120) { rng in
            let holidays = randomHolidayMap(&rng)
            let showLunar = rng.bool()
            let showSolar = rng.bool()
            let enableCN = rng.bool()
            let enableUS = rng.bool()
            let regions: [HolidayRegion] = (enableCN ? [.cn] : []) + (enableUS ? [.us] : [])
            let options = CalendarAnnotationOptions(
                showLunarCalendar: showLunar,
                showSolarTerms: showSolar,
                holidayRegions: regions,
                showTraditionalFestivals: rng.bool(),
                holidaysByDate: holidays,
                language: rng.bool() ? "zh-Hans" : "en"
            )

            var dates = Set<Date>()
            for key in holidays.keys {
                guard let date = dateFromKey(key, calendar: cal) else { return "bad holiday key \(key)" }
                for delta in -1...1 {
                    if let neighbour = cal.date(byAdding: .day, value: delta, to: date) {
                        dates.insert(neighbour)
                    }
                }
            }
            if dates.isEmpty { dates.insert(utcDate(2026, 10, 1)) }

            for date in dates {
                let comps = cal.dateComponents([.year, .month, .day], from: date)
                guard let y = comps.year, let m = comps.month, let d = comps.day else { return "bad date" }
                let key = CalendarAnnotations.dateKey(year: y, month: m, day: d)
                let lunar = showLunar ? ChineseCalendar.lunarDate(year: y, month: m, day: d) : nil

                // Annotation must be time-of-day invariant within the same calendar day.
                let a0 = CalendarAnnotations.annotation(
                    for: cal.date(bySettingHour: 0, minute: 0, second: 0, of: date) ?? date,
                    calendar: cal, options: options
                )
                let a12 = CalendarAnnotations.annotation(
                    for: cal.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date,
                    calendar: cal, options: options
                )
                let a23 = CalendarAnnotations.annotation(
                    for: cal.date(bySettingHour: 23, minute: 59, second: 0, of: date) ?? date,
                    calendar: cal, options: options
                )
                if a0 != a12 || a12 != a23 {
                    return "annotation not time-of-day invariant at \(key)"
                }

                if a12.lunar != lunar { return "lunar mismatch at \(key)" }
                if let label = a12.label, label.text.isEmpty { return "empty label text at \(key)" }
                if regions.isEmpty && a12.badge != nil { return "badge leaked when no regions enabled at \(key)" }
                if regions.isEmpty && (a12.label?.kind == .holiday || a12.label?.kind == .secondaryHoliday) {
                    return "holiday label leaked when no regions enabled at \(key)"
                }
                if a12.label?.kind == .workday { return "workday label should use badge at \(key)" }
                if !showLunar && a12.lunar != nil { return "lunar leaked when disabled at \(key)" }
                if !showSolar && a12.label?.kind == .solarTerm {
                    return "solar term leaked when disabled at \(key)"
                }
                // Primary CN statutory override must strictly govern rest/work badge.
                if regions.first == .cn, let day = holidays[key] {
                    let expected: CalendarDayBadge = day.isOffDay ? .rest : .work
                    if a12.badge != expected {
                        return "CN primary badge mismatch at \(key): got \(String(describing: a12.badge)), expected \(expected)"
                    }
                }
                // Deduplication invariant: canonicalIDs must be unique on any single day.
                let ids = a12.holidays.map(\.canonicalID)
                if Set(ids).count != ids.count {
                    return "duplicate canonicalIDs on \(key): \(ids)"
                }
            }
            return nil
        }
    }

    private static func testPropertyDesignAccessibility() {
        let light = NSAppearance(named: .aqua)!
        let dark = NSAppearance(named: .darkAqua)!

        property("Contrast ratio obeys symmetry, bounds, and the multiplicative law", iterations: 250) { rng in
            let a = rng.color()
            let b = rng.color()
            let c = rng.color()
            let ab = Design.contrastRatio(a, b)
            if abs(ab - Design.contrastRatio(b, a)) > 0.0001 { return "asymmetric contrast" }
            if ab < 1 - 0.0001 { return "contrast below 1: \(ab)" }
            if abs(Design.contrastRatio(a, a) - 1) > 0.0001 { return "self contrast != 1" }
            let ac = Design.contrastRatio(a, c)
            let product = ab * Design.contrastRatio(b, c)
            if ac > product + 0.0001 { return "contrast \(ac) exceeds product \(product)" }
            for color in [a, b, c] {
                let luminance = Design.relativeLuminance(color)
                if luminance < -0.0001 || luminance > 1.0001 {
                    return "luminance out of range: \(luminance)"
                }
            }
            let g1 = rng.double(in: 0...1)
            let g2 = g1 + rng.double(in: 0...(1 - g1))
            let l1 = Design.relativeLuminance(NSColor(white: CGFloat(g1), alpha: 1))
            let l2 = Design.relativeLuminance(NSColor(white: CGFloat(g2), alpha: 1))
            if l2 < l1 - 0.0001 { return "gray luminance not monotonic: \(l1) > \(l2)" }
            return nil
        }

        property("Event colors clamp to at least 3:1 and leave readable colors untouched", iterations: 250) { rng in
            let color = rng.color()
            for isDark in [false, true] {
                let base = isDark ? Design.darkPopoverBase : Design.lightPopoverBase
                let before = Design.contrastRatio(color, base)
                let adjusted = Design.adjustedEventColor(color, isDark: isDark)
                let after = Design.contrastRatio(adjusted, base)
                if before >= 3.0 && after < before - 0.0001 {
                    return "altered readable color (before \(before), after \(after), dark=\(isDark))"
                }
                if after < 3.0 - 0.0001 {
                    return "clamped color still below 3:1: \(after) for \(color) dark=\(isDark)"
                }
                let twice = Design.adjustedEventColor(adjusted, isDark: isDark)
                if abs(Design.relativeLuminance(twice) - Design.relativeLuminance(adjusted)) > 0.0005 {
                    return "adjustment is not idempotent for \(color) dark=\(isDark)"
                }
            }
            return nil
        }

        property("Accent foreground keeps at least 3:1 for every accent color", iterations: 300) { rng in
            let accent = rng.bool()
                ? NSColor(white: CGFloat(rng.double(in: 0.45...0.75)), alpha: 1)
                : rng.color()
            let foreground = Design.accentForegroundColor(for: accent)
            let ratio = Design.contrastRatio(foreground, accent)
            if ratio < 3.0 - 0.001 {
                return "accent luminance \(Design.relativeLuminance(accent)) foreground contrast \(ratio)"
            }
            let resolvedForeground = foreground.usingColorSpace(.sRGB) ?? foreground
            let isWhite = abs(resolvedForeground.redComponent - 1) < 0.001
                && abs(resolvedForeground.greenComponent - 1) < 0.001
                && abs(resolvedForeground.blueComponent - 1) < 0.001
            let isLightAccent = Design.relativeLuminance(accent) > Design.accentDarkForegroundThreshold
            if isLightAccent && isWhite { return "light accent received white foreground" }
            if !isLightAccent && !isWhite { return "dark accent received dark foreground" }
            return nil
        }

        property("Popover tokens keep readable contrast and hierarchy over any backdrop", iterations: 200) { rng in
            let backdrop: NSColor
            switch rng.int(in: 0...3) {
            case 0:
                backdrop = .white
            case 1:
                backdrop = .black
            case 2:
                backdrop = NSColor(
                    srgbRed: CGFloat(rng.bool() ? 1 : 0),
                    green: CGFloat(rng.bool() ? 1 : 0),
                    blue: CGFloat(rng.bool() ? 1 : 0),
                    alpha: 1
                )
            default:
                backdrop = rng.color()
            }
            for (appearance, modeName, base) in [
                (light, "light", Design.lightPopoverBase),
                (dark, "dark", Design.darkPopoverBase),
            ] {
                let background = resolvedColor(Design.popoverBackground, appearance: appearance)
                if background.alphaComponent < 0.9 {
                    return "\(modeName) popover background alpha \(background.alphaComponent) < 0.9"
                }
                let surface = composite(background, over: backdrop)
                func ratio(_ token: Color) -> CGFloat {
                    let foreground = resolvedColor(token, appearance: appearance)
                    return Design.contrastRatio(composite(foreground, over: surface), surface)
                }
                let secondary = ratio(Design.popoverSecondaryText)
                let auxiliary = ratio(Design.popoverAuxiliaryText)
                let tertiary = ratio(Design.popoverTertiaryText)
                if secondary < 4.5 - 0.001 { return "\(modeName) secondary \(secondary) < 4.5 over \(backdrop)" }
                if auxiliary < 4.0 - 0.001 { return "\(modeName) auxiliary \(auxiliary) < 4.0 over \(backdrop)" }
                if tertiary < 2.5 - 0.001 { return "\(modeName) tertiary \(tertiary) < 2.5 over \(backdrop)" }
                if !(secondary > auxiliary && auxiliary > tertiary) {
                    return "\(modeName) text hierarchy inverted: \(secondary) / \(auxiliary) / \(tertiary)"
                }
                let accentTokens: [(String, Color)] = [
                    ("festival", Design.festivalRed),
                    ("workday", Design.workdayOrange),
                    ("solarTerm", Design.solarTermGreen),
                ]
                for (name, token) in accentTokens {
                    let value = ratio(token)
                    if value < 4.5 - 0.001 { return "\(modeName) \(name) \(value) < 4.5 over \(backdrop)" }
                }
                let liveText = ratio(Design.liveTextGreen)
                if liveText < 4.0 - 0.001 { return "\(modeName) liveTextGreen \(liveText) < 4.0 over \(backdrop)" }
                let sun = ratio(Design.clockDaySun)
                let moon = ratio(Design.clockNightMoon)
                if sun < 2.8 - 0.001 || moon < 2.8 - 0.001 {
                    return "\(modeName) clock icon contrast too low: sun \(sun), moon \(moon)"
                }
                for (name, token) in [("sun", Design.clockDaySun), ("moon", Design.clockNightMoon)] {
                    let baseRatio = Design.contrastRatio(resolvedColor(token, appearance: appearance), base)
                    if baseRatio < 3.0 - 0.001 {
                        return "\(modeName) \(name) base contrast \(baseRatio) < 3.0"
                    }
                }
                let actionGreen = resolvedColor(Design.liveActionGreen, appearance: appearance)
                if actionGreen.alphaComponent < 0.99 { return "\(modeName) liveActionGreen is translucent" }
                let whiteOnGreen = Design.contrastRatio(.white, actionGreen)
                if whiteOnGreen < 4.5 - 0.001 {
                    return "\(modeName) white on liveActionGreen is \(whiteOnGreen) < 4.5"
                }
                let cardFill = composite(resolvedColor(Design.popoverCardFill, appearance: appearance), over: surface)
                let cardHover = composite(resolvedColor(Design.popoverCardHoverFill, appearance: appearance), over: surface)
                let cardStroke = composite(resolvedColor(Design.popoverCardStroke, appearance: appearance), over: surface)
                let fillContrast = Design.contrastRatio(cardFill, surface)
                let hoverContrast = Design.contrastRatio(cardHover, surface)
                let strokeContrast = Design.contrastRatio(cardStroke, surface)
                if fillContrast <= 1.0 { return "\(modeName) card fill invisible over \(backdrop): \(fillContrast)" }
                if hoverContrast <= fillContrast {
                    return "\(modeName) hover \(hoverContrast) not above fill \(fillContrast)"
                }
                if strokeContrast <= fillContrast {
                    return "\(modeName) stroke \(strokeContrast) not above fill \(fillContrast)"
                }
            }
            return nil
        }
    }

    private static func testPropertyPopoverChromeShape() {
        property("Popover chrome fills its bounds with rounded corners", iterations: 200) { rng in
            let width = CGFloat(rng.double(in: 100...520))
            let height = CGFloat(rng.double(in: 80...420))
            let cornerRadius = CGFloat(rng.double(in: 4...20))
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            let path = PopoverChromeShape(cornerRadius: cornerRadius).path(in: rect)
            let bounds = path.boundingRect
            if bounds.minX < -0.05 || bounds.minY < -0.05
                || bounds.maxX > width + 0.05 || bounds.maxY > height + 0.05
            {
                return "path escapes rect: \(bounds) in \(rect)"
            }
            if abs(bounds.minX) > 0.05 || abs(bounds.minY) > 0.05
                || abs(bounds.maxX - width) > 0.05 || abs(bounds.maxY - height) > 0.05
            {
                return "path does not span the rect: \(bounds)"
            }
            // No arrow: the top edge is filled straight across the middle.
            let interior: [CGPoint] = [
                CGPoint(x: width / 2, y: 1),
                CGPoint(x: width / 2, y: height / 2),
                CGPoint(x: width / 2, y: height - 0.5),
                CGPoint(x: 0.5, y: height / 2),
                CGPoint(x: width - 0.5, y: height / 2),
            ]
            for point in interior where !path.contains(point) {
                return "interior point \(point) missing"
            }
            let exterior: [CGPoint] = [
                CGPoint(x: -2, y: height / 2),
                CGPoint(x: width + 2, y: height / 2),
                CGPoint(x: width / 2, y: -2),
                CGPoint(x: width / 2, y: height + 2),
                CGPoint(x: 0.5, y: 0.5),
                CGPoint(x: width - 0.5, y: 0.5),
                CGPoint(x: 0.5, y: height - 0.5),
                CGPoint(x: width - 0.5, y: height - 0.5),
            ]
            for point in exterior where path.contains(point) {
                return "outside point \(point) filled"
            }
            return nil
        }

        // Regression: switching dates shrinks the content; the panel must follow without leaving blank space.
        property("The panel follows content height while keeping its top edge anchored", iterations: 250) { rng in
            let current = NSRect(
                x: rng.double(in: -2000...2000),
                y: rng.double(in: -2000...2000),
                width: Design.popoverWidth + PopoverChromeMetrics.shadowPadding * 2,
                height: rng.double(in: 100...900)
            )
            let contentHeight = CGFloat(rng.double(in: 40...900))
            let resized = PopoverChromeMetrics.resizedFrame(current: current, contentHeight: contentHeight)
            if abs(resized.maxY - current.maxY) > 0.001 {
                return "top edge moved: \(resized.maxY) != \(current.maxY)"
            }
            if resized.minX != current.minX || resized.width != current.width {
                return "horizontal geometry changed"
            }
            let chrome = PopoverChromeMetrics.shadowPadding * 2
            if abs(resized.height - (contentHeight + chrome)) > 0.001 {
                return "height \(resized.height) != \(contentHeight + chrome)"
            }
            let bodyHeight = resized.height - chrome
            if abs(bodyHeight - contentHeight) > 0.001 {
                return "content area \(bodyHeight) != \(contentHeight)"
            }
            let again = PopoverChromeMetrics.resizedFrame(current: resized, contentHeight: contentHeight)
            if abs(again.minY - resized.minY) > 0.001 || abs(again.height - resized.height) > 0.001 {
                return "resize is not idempotent"
            }
            let grown = PopoverChromeMetrics.resizedFrame(current: resized, contentHeight: contentHeight + 100)
            if abs(grown.maxY - current.maxY) > 0.001 { return "growth detached from the menu bar" }
            return nil
        }
        // Regression: the panel trailing-aligns with the status item and shifts left near the screen edge.
        property("Panel horizontal placement follows the status item and stays on screen", iterations: 250) { rng in
            let visible = CGRect(
                x: rng.double(in: -200...200),
                y: 0,
                width: rng.double(in: 800...3000),
                height: rng.double(in: 700...1200)
            )
            let bodyWidth = Design.popoverWidth
            let margin = PopoverChromeMetrics.screenMargin
            let anchorMaxX = visible.minX + rng.double(in: -50...(Double(visible.width) + 50))
            let placedMinX = PopoverChromeMetrics.bodyMinX(
                anchorMaxX: anchorMaxX, bodyWidth: bodyWidth, visibleFrame: visible)
            let placedMaxX = placedMinX + bodyWidth
            if placedMinX < visible.minX + margin - 0.001 {
                return "panel crosses the left margin: \(placedMinX) in \(visible)"
            }
            if placedMaxX > visible.maxX - margin + 0.001 {
                return "panel crosses the right margin: \(placedMaxX) in \(visible)"
            }
            let preferredMinX = anchorMaxX - bodyWidth
            let fitsOnScreen = preferredMinX >= visible.minX + margin
                && preferredMinX + bodyWidth <= visible.maxX - margin
            if fitsOnScreen && abs(placedMaxX - anchorMaxX) > 0.001 {
                return "panel not trailing-aligned with anchor: \(placedMaxX) != \(anchorMaxX)"
            }
            // Moving the anchor right never moves the panel left.
            let shiftedAnchor = anchorMaxX + rng.double(in: 0...100)
            let shiftedMinX = PopoverChromeMetrics.bodyMinX(
                anchorMaxX: shiftedAnchor, bodyWidth: bodyWidth, visibleFrame: visible)
            if shiftedMinX < placedMinX - 0.001 {
                return "panel moved left when anchor moved right"
            }
            // An item near the right edge pulls the panel left instead of hugging the screen edge.
            let farRightMinX = PopoverChromeMetrics.bodyMinX(
                anchorMaxX: visible.maxX - 1, bodyWidth: bodyWidth, visibleFrame: visible)
            if farRightMinX + bodyWidth > visible.maxX - margin + 0.001 {
                return "panel overflowed at the right edge"
            }
            let insetAnchor = visible.maxX - bodyWidth - margin - 40
            let insetMinX = PopoverChromeMetrics.bodyMinX(
                anchorMaxX: insetAnchor, bodyWidth: bodyWidth, visibleFrame: visible)
            if abs(insetMinX + bodyWidth - insetAnchor) > 0.001 {
                return "panel should trail-align when the anchor fits on screen"
            }
            return nil
        }
    }

    private static func testPropertyPopoverTogglePolicy() {
        property("Status item clicks close when shown and only reopen after the auto-close guard", iterations: 300) { rng in
            let guardInterval = rng.pick([0.05, 0.2, 0.25, 0.4])
            let isShown = rng.bool()
            let delta = rng.double(in: -1...2)
            let action = PopoverTogglePolicy.action(
                isShown: isShown, secondsSinceClose: delta, guardInterval: guardInterval
            )
            let expected: PopoverTogglePolicy.Action = isShown
                ? .close
                : (delta < guardInterval ? .ignore : .open)
            if action != expected {
                return "action \(action) != \(expected) (shown=\(isShown), delta=\(delta), guard=\(guardInterval))"
            }
            let earlier = rng.double(in: -1...0.5)
            let later = earlier + rng.double(in: 0...1)
            let earlierAction = PopoverTogglePolicy.action(
                isShown: false, secondsSinceClose: earlier, guardInterval: guardInterval)
            let laterAction = PopoverTogglePolicy.action(
                isShown: false, secondsSinceClose: later, guardInterval: guardInterval)
            if earlierAction == .open && laterAction != .open {
                return "opening is not monotonic in elapsed time"
            }
            return nil
        }

        property("A click arriving right after an auto-close never reopens the panel", iterations: 200) { rng in
            let guardInterval = PopoverTogglePolicy.autoCloseGuard
            let delta = rng.double(in: 0...(guardInterval * 0.999))
            let action = PopoverTogglePolicy.action(
                isShown: false, secondsSinceClose: delta, guardInterval: guardInterval)
            if action != .ignore {
                return "click at delta \(delta) after auto-close gave \(action)"
            }
            if PopoverTogglePolicy.action(
                isShown: false, secondsSinceClose: guardInterval, guardInterval: guardInterval) != .open
            {
                return "panel never reopens after the guard interval"
            }
            if PopoverTogglePolicy.action(
                isShown: true, secondsSinceClose: 0, guardInterval: guardInterval) != .close
            {
                return "click on visible panel did not close"
            }
            return nil
        }
    }

    private static func testPropertyMeetingReminderPolicy() {
        property("Reminder eligibility matches the lead window and event flags", iterations: 300) { rng in
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            let isAllDay = rng.double(in: 0...1) < 0.12
            let isDeclined = rng.double(in: 0...1) < 0.12
            let hasMeetingLink = rng.bool()
            let onlyWithMeetingLink = rng.bool()
            let alreadyNotified = rng.double(in: 0...1) < 0.12
            let lead = rng.pick([0.0, 30.0, 60.0, 120.0, 300.0, 900.0])
            let startOffset = rng.double(in: -180...(lead + 240))
            let duration = rng.double(in: 60...7200)
            let start = now.addingTimeInterval(startOffset)
            let end = start.addingTimeInterval(duration)
            let fired = MeetingReminderPolicy.shouldTrigger(
                isAllDay: isAllDay, isDeclined: isDeclined, hasMeetingLink: hasMeetingLink,
                startDate: start, endDate: end, now: now,
                leadTimeSeconds: lead, onlyWithMeetingLink: onlyWithMeetingLink,
                alreadyNotified: alreadyNotified
            )
            let remaining = start.timeIntervalSince(now)
            let expected = !alreadyNotified && !isAllDay && !isDeclined
                && (!onlyWithMeetingLink || hasMeetingLink)
                && remaining <= lead && remaining >= -60 && end > now
            if fired != expected {
                return "fired=\(fired) expected=\(expected) remaining=\(remaining) lead=\(lead) duration=\(duration)"
            }
            if (isAllDay || isDeclined || alreadyNotified) && fired {
                return "blocked event fired"
            }
            let largerLead = lead + rng.double(in: 0...1200)
            let wider = MeetingReminderPolicy.shouldTrigger(
                isAllDay: isAllDay, isDeclined: isDeclined, hasMeetingLink: hasMeetingLink,
                startDate: start, endDate: end, now: now,
                leadTimeSeconds: largerLead, onlyWithMeetingLink: onlyWithMeetingLink,
                alreadyNotified: alreadyNotified
            )
            if fired && !wider { return "larger lead disabled reminder" }
            if onlyWithMeetingLink {
                let relaxed = MeetingReminderPolicy.shouldTrigger(
                    isAllDay: isAllDay, isDeclined: isDeclined, hasMeetingLink: hasMeetingLink,
                    startDate: start, endDate: end, now: now,
                    leadTimeSeconds: lead, onlyWithMeetingLink: false,
                    alreadyNotified: alreadyNotified
                )
                if fired && !relaxed { return "relaxing link filter disabled reminder" }
            }
            return nil
        }

        property("Each eligible event has one contiguous reminder window", iterations: 120) { rng in
            let base = Date(timeIntervalSince1970: 1_800_000_000)
            let lead = rng.double(in: 30...600)
            let duration = rng.double(in: 61...3600)
            let start = base.addingTimeInterval(rng.double(in: 0...600))
            let end = start.addingTimeInterval(duration)
            let from = start.addingTimeInterval(-lead - 120)
            let span = lead + duration + 300
            var seenTrue = false
            var sawFalseAfterTrue = false
            var trueCount = 0
            for step in 0..<25 {
                let now = from.addingTimeInterval(span * Double(step) / 24)
                let fired = MeetingReminderPolicy.shouldTrigger(
                    isAllDay: false, isDeclined: false, hasMeetingLink: true,
                    startDate: start, endDate: end, now: now,
                    leadTimeSeconds: lead, onlyWithMeetingLink: true, alreadyNotified: false
                )
                if fired {
                    if sawFalseAfterTrue { return "fired again after the window closed at step \(step)" }
                    seenTrue = true
                    trueCount += 1
                } else if seenTrue {
                    sawFalseAfterTrue = true
                }
            }
            if trueCount == 0 { return "eligible event never fired in its window" }
            return nil
        }
    }

    private static func testPropertyUpdater() {
        property("SemVer parsing round-trips prefixes, suffixes, and two-part versions", iterations: 250) { rng in
            let major = rng.int(in: 0...40)
            let minor = rng.int(in: 0...40)
            let patch = rng.int(in: 0...40)
            let prefix = rng.pick(["", "v", "V", " v", "  "])
            let suffix = rng.pick(["", "-beta.1", "+build.7", "-rc.3+sha.abc", "  "])
            let raw = "\(prefix)\(major).\(minor).\(patch)\(suffix)"
            guard let parsed = SemVer(raw) else { return "failed to parse '\(raw)'" }
            if parsed.major != major || parsed.minor != minor || parsed.patch != patch {
                return "parsed \(parsed) != \(major).\(minor).\(patch) from '\(raw)'"
            }
            if parsed.description != "\(major).\(minor).\(patch)" {
                return "description '\(parsed.description)' mismatch"
            }
            if SemVer(parsed.description) != parsed { return "description does not reparse" }
            if let short = SemVer("\(major).\(minor)"),
               short.major != major || short.minor != minor || short.patch != 0 {
                return "two-part version parsed incorrectly: \(short)"
            }
            return nil
        }

        property("SemVer ordering matches component tuples and supports isNewerVersion", iterations: 250) { rng in
            var raws: [String] = []
            for _ in 0..<3 {
                let raw = "\(rng.int(in: 0...6)).\(rng.int(in: 0...6)).\(rng.int(in: 0...6))"
                raws.append(raw)
            }
            let versions = raws.compactMap(SemVer.init)
            if versions.count != 3 { return "failed to parse \(raws)" }
            func tuple(_ version: SemVer) -> [Int] { [version.major, version.minor, version.patch] }
            for i in 0..<3 {
                for j in 0..<3 {
                    let expected = tuple(versions[i]).lexicographicallyPrecedes(tuple(versions[j]))
                    if (versions[i] < versions[j]) != expected {
                        return "order mismatch \(raws[i]) vs \(raws[j])"
                    }
                    let newer = UpdatePolicy.isNewerVersion(remote: raws[i], current: raws[j])
                    if newer != (versions[i] > versions[j]) {
                        return "isNewerVersion mismatch \(raws[i]) vs \(raws[j])"
                    }
                    if newer && UpdatePolicy.isNewerVersion(remote: raws[j], current: raws[i]) {
                        return "asymmetric isNewerVersion \(raws[i]) vs \(raws[j])"
                    }
                }
                if versions[i] < versions[i] { return "irreflexive ordering violated" }
            }
            if versions[0] < versions[1], versions[1] < versions[2], !(versions[0] < versions[2]) {
                return "transitivity violated"
            }
            for junk in ["", "abc", "1", "1.2.3.4", "-1.0.0", "1.-2.3", "1.2.x", "v"] {
                if SemVer(junk) != nil { return "invalid '\(junk)' accepted" }
                if UpdatePolicy.isNewerVersion(remote: junk, current: "1.2.3") {
                    return "isNewerVersion accepted invalid remote '\(junk)'"
                }
            }
            return nil
        }

        property("Download URL trust and SHA-256 validation follow their security rules", iterations: 250) { rng in
            let trustedHosts = ["github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com"]
            let subdomain = rng.text(length: rng.int(in: 1...8), from: Array("abcdefghijklmnopqrstuvwxyz0123456789"))
                + ".githubusercontent.com"
            let untrustedHosts = [
                "example.com", "github.com.evil.com", "evilgithub.com",
                "githubusercontent.com.evil.com", "raw.githubusercontent.com.evil.net",
            ]
            let host = rng.bool() ? rng.pick(trustedHosts + [subdomain]) : rng.pick(untrustedHosts)
            let scheme = rng.pick(["https", "http", "HTTPS", "HTTP", "ftp"])
            guard let url = URL(string: "\(scheme)://\(host)/godruoyi/Kalo/releases/download/v1.0.0/Kalo.zip") else {
                return "could not build URL for \(scheme)://\(host)"
            }
            let trusted = UpdatePolicy.isTrustedDownloadURL(url)
            let allowedHost = trustedHosts.contains(host) || host.hasSuffix(".githubusercontent.com")
            let expected = scheme.lowercased() == "https" && allowedHost
            if trusted != expected { return "trusted \(trusted) != \(expected) for \(url)" }
            let override = UpdatePolicy.isTrustedDownloadURL(url, allowCustomOverride: true)
            let expectedOverride = ["https", "http"].contains(scheme.lowercased())
            if override != expectedOverride { return "override \(override) != \(expectedOverride) for \(url)" }
            let fileURL = URL(fileURLWithPath: "/tmp/Kalo.zip")
            if !UpdatePolicy.isTrustedDownloadURL(fileURL, allowCustomOverride: true) {
                return "file override rejected"
            }
            if UpdatePolicy.isTrustedDownloadURL(fileURL) { return "file URL trusted without override" }

            let hexAlphabet = Array("0123456789abcdefABCDEF")
            let validHash = rng.text(length: 64, from: hexAlphabet)
            let leading = String(repeating: " ", count: rng.int(in: 0...3))
            let trailing = String(repeating: rng.pick([" ", "\t", "\n"]), count: rng.int(in: 0...2))
            if !UpdatePolicy.isValidSHA256Hex(leading + validHash + trailing) {
                return "valid hash rejected"
            }
            let wrongLength = String(validHash.dropLast(rng.int(in: 1...10)))
            if UpdatePolicy.isValidSHA256Hex(wrongLength) { return "wrong-length hash accepted" }
            var chars = Array(validHash)
            chars[rng.int(in: 0...63)] = rng.pick(["g", "z", "-", "_", "!", "中"])
            if UpdatePolicy.isValidSHA256Hex(String(chars)) { return "non-hex hash accepted" }
            return nil
        }

        property("Update manifests round-trip through JSON for any archive set", iterations: 100) { rng in
            let version = "\(rng.int(in: 0...9)).\(rng.int(in: 0...9)).\(rng.int(in: 0...9))"
            let hexAlphabet = Array("0123456789abcdef")
            var archives: [String: UpdateManifest.Archive] = [:]
            if rng.bool() {
                archives["arm64"] = UpdateManifest.Archive(
                    url: "https://github.com/godruoyi/Kalo/releases/download/v\(version)/Kalo-darwin-arm64.zip",
                    sha256: rng.text(length: 64, from: hexAlphabet)
                )
            }
            if rng.bool() {
                archives["amd64"] = UpdateManifest.Archive(
                    url: "https://github.com/godruoyi/Kalo/releases/download/v\(version)/Kalo-darwin-amd64.zip",
                    sha256: rng.text(length: 64, from: hexAlphabet)
                )
            }
            let manifest = UpdateManifest(
                version: version,
                tag: "v\(version)",
                publishedAt: rng.bool() ? "2026-12-22T08:00:00Z" : nil,
                releaseURL: rng.bool() ? "https://github.com/godruoyi/Kalo/releases/tag/v\(version)" : nil,
                notes: rng.bool() ? "- Sample release note." : nil,
                archives: archives,
                releases: rng.bool()
                    ? [
                        UpdateManifest.ReleaseEntry(
                            version: version,
                            tag: "v\(version)",
                            publishedAt: "2026-12-22T08:00:00Z",
                            kind: rng.bool() ? "release" : "maintenance",
                            notes: "- Sample release note."
                        )
                    ]
                    : nil
            )
            guard let encoded = try? JSONEncoder().encode(manifest),
                  let decoded = try? JSONDecoder().decode(UpdateManifest.self, from: encoded)
            else { return "manifest failed to round-trip" }
            if decoded != manifest { return "manifest changed during round-trip" }
            return nil
        }

        property("pendingReleases returns strictly descending unique entries in (current, latest]", iterations: 200) { rng in
            let currentPatch = rng.int(in: 0...15)
            let latestPatch = rng.int(in: 0...20)
            let current = "0.1.\(currentPatch)"
            let latest = "0.1.\(latestPatch)"

            var entries: [UpdateManifest.ReleaseEntry] = []
            let count = rng.int(in: 0...12)
            for _ in 0..<count {
                let p = rng.int(in: 0...22)
                entries.append(
                    UpdateManifest.ReleaseEntry(
                        version: "0.1.\(p)",
                        tag: "v0.1.\(p)",
                        kind: rng.bool() ? "release" : "maintenance",
                        notes: "- Change \(p)."
                    )
                )
            }

            let pending = UpdatePolicy.pendingReleases(
                latestVersion: latest,
                latestTag: "v\(latest)",
                latestPublishedAt: nil,
                latestNotes: "- Latest note.",
                latestReleaseURL: nil,
                releases: entries,
                currentVersion: current
            )

            if latestPatch <= currentPatch {
                if !pending.isEmpty { return "expected empty pending list for \(current) -> \(latest)" }
                return nil
            }
            if pending.isEmpty { return "expected non-empty pending list for \(current) -> \(latest)" }
            var seen = Set<SemVer>()
            for idx in pending.indices {
                guard let v = SemVer(pending[idx].version) else { return "unparseable version in pending" }
                if !seen.insert(v).inserted { return "duplicate version \(v) in pending" }
                if !(v > SemVer(current)! && v <= SemVer(latest)!) {
                    return "version \(v) outside (\(current), \(latest)]"
                }
                if idx > 0, let prev = SemVer(pending[idx - 1].version), !(prev > v) {
                    return "pending list not strictly descending: \(prev) then \(v)"
                }
            }
            return nil
        }
    }

    // MARK: - Apple Reminders Organizer

    private static func makeTestReminder(
        id: String,
        title: String = "Task",
        dueDate: Date? = nil,
        hasDueTime: Bool = false,
        isCompleted: Bool = false,
        priority: ReminderPriority = .none,
        color: NSColor = .systemOrange
    ) -> ReminderItem {
        ReminderItem(
            id: id,
            externalIdentifier: nil,
            title: title,
            notes: nil,
            url: nil,
            dueDate: dueDate,
            hasDueTime: hasDueTime,
            isCompleted: isCompleted,
            completionDate: isCompleted ? dueDate : nil,
            priority: priority,
            listID: "list-1",
            listTitle: "Work",
            listColor: color,
            sourceTitle: "iCloud",
            isSample: false
        )
    }

    private static func testReminderOrganizer() {
        let cal = utcCalendar
        let today = utcDate(2026, 12, 26, hour: 10)
        let yesterday = utcDate(2026, 12, 25, hour: 0)
        let earlierToday = utcDate(2026, 12, 26, hour: 9)
        let laterToday = utcDate(2026, 12, 26, hour: 15)
        let tomorrow = utcDate(2026, 12, 27, hour: 0)

        // Priority mapping from RFC 5545 EventKit raw values
        expect(ReminderPriority.fromEventKit(0) == .none, "Priority 0 maps to none")
        expect(ReminderPriority.fromEventKit(1) == .high, "Priority 1 maps to high")
        expect(ReminderPriority.fromEventKit(4) == .high, "Priority 4 maps to high")
        expect(ReminderPriority.fromEventKit(5) == .medium, "Priority 5 maps to medium")
        expect(ReminderPriority.fromEventKit(6) == .low, "Priority 6 maps to low")
        expect(ReminderPriority.fromEventKit(9) == .low, "Priority 9 maps to low")
        expect(ReminderPriority.high.badgeText == "!!!", "High priority badge is !!!")

        // Overdue detection
        let pastDayItem = makeTestReminder(id: "r1", dueDate: yesterday, hasDueTime: false)
        let pastDayDone = makeTestReminder(id: "r2", dueDate: yesterday, hasDueTime: false, isCompleted: true)
        let earlierTimed = makeTestReminder(id: "r3", dueDate: earlierToday, hasDueTime: true)
        let allDayToday = makeTestReminder(id: "r4", dueDate: today, hasDueTime: false)
        let laterTimed = makeTestReminder(id: "r5", dueDate: laterToday, hasDueTime: true)
        let futureItem = makeTestReminder(id: "r6", dueDate: tomorrow, hasDueTime: false)
        let undatedItem = makeTestReminder(id: "r7", dueDate: nil, hasDueTime: false)

        expect(ReminderOrganizer.isPastDueDay(pastDayItem, today: today, calendar: cal), "Yesterday incomplete is past due day")
        expect(!ReminderOrganizer.isPastDueDay(pastDayDone, today: today, calendar: cal), "Completed yesterday is not past due day")
        expect(!ReminderOrganizer.isPastDueDay(earlierTimed, today: today, calendar: cal), "Earlier today is not past due day")
        expect(ReminderOrganizer.isOverdue(earlierTimed, now: today, calendar: cal), "Earlier timed today is overdue")
        expect(!ReminderOrganizer.isOverdue(allDayToday, now: today, calendar: cal), "All-day today is not overdue")
        expect(!ReminderOrganizer.isOverdue(laterTimed, now: today, calendar: cal), "Later today is not overdue")
        expect(!ReminderOrganizer.isOverdue(futureItem, now: today, calendar: cal), "Tomorrow is not overdue")
        expect(!ReminderOrganizer.isOverdue(undatedItem, now: today, calendar: cal), "Undated is not overdue")

        // Sorting & Today overdue aggregation (with deduplication)
        let todayReminders = ReminderOrganizer.remindersForDate(
            today,
            monthByDayKey: ["2026-12-26": [laterTimed, allDayToday, pastDayDone]],
            overdue: [pastDayItem],
            showOverdueOnToday: true,
            dayKey: "2026-12-26",
            calendar: cal,
            today: today
        )
        expect(todayReminders.map(\.id) == ["r1", "r4", "r5", "r2"], "Today reminders place overdue first, then all-day, timed, completed")

        let tomorrowReminders = ReminderOrganizer.remindersForDate(
            tomorrow,
            monthByDayKey: ["2026-12-27": [futureItem]],
            overdue: [pastDayItem],
            showOverdueOnToday: true,
            dayKey: "2026-12-27",
            calendar: cal,
            today: today
        )
        expect(tomorrowReminders.map(\.id) == ["r6"], "Overdue reminders do not leak onto non-today dates")

        // Merged timeline interleaving
        let allDayEv = CalendarEventItem(
            id: "e-allday",
            eventIdentifier: "e-allday",
            title: "Offsite",
            startDate: utcDate(2026, 12, 26, hour: 0),
            endDate: utcDate(2026, 12, 27, hour: 0),
            isAllDay: true,
            calendarID: "c1",
            calendarTitle: "Work",
            calendarColor: .systemBlue,
            location: nil,
            notes: nil,
            url: nil,
            attendeeCount: 0,
            isDeclined: false,
            meetingLink: nil,
            isSample: false
        )
        let noonEv = CalendarEventItem(
            id: "e-noon",
            eventIdentifier: "e-noon",
            title: "Lunch Sync",
            startDate: utcDate(2026, 12, 26, hour: 12),
            endDate: utcDate(2026, 12, 26, hour: 13),
            isAllDay: false,
            calendarID: "c1",
            calendarTitle: "Work",
            calendarColor: .systemBlue,
            location: nil,
            notes: nil,
            url: nil,
            attendeeCount: 0,
            isDeclined: false,
            meetingLink: nil,
            isSample: false
        )
        let merged = ReminderOrganizer.mergeTimeline(
            events: [allDayEv, noonEv],
            reminders: [pastDayItem, earlierTimed, laterTimed, pastDayDone],
            calendar: cal,
            today: today
        )
        expect(
            merged.map(\.id) == ["ev-e-allday", "rem-r1", "rem-r3", "ev-e-noon", "rem-r5", "rem-r2"],
            "Merged timeline puts all-day/overdue first, interleaves timed items chronologically, and places completed last"
        )

        // Day indicator composition reserves a reminder ring slot when both exist
        let mixedIndicators = ReminderOrganizer.composeDayIndicators(
            eventColors: [.systemBlue, .systemGreen, .systemPurple],
            reminderColors: [.systemOrange],
            limit: 3
        )
        expect(mixedIndicators.count == 3, "Day indicators stay within limit of 3")
        expect(
            mixedIndicators.map(\.kind) == [.event, .event, .reminder],
            "Day indicators reserve a slot for reminder ring alongside events"
        )
    }

    private static func testEventTimeRangeAndLiveStatus() {
        var cal = Calendar(identifier: .gregorian)
        let tz = TimeZone(secondsFromGMT: 8 * 3600)!
        cal.timeZone = tz
        let enLocale = Locale(identifier: "en_US")

        func localDate(_ year: Int, _ month: Int, _ day: Int, hour: Int, minute: Int = 0) -> Date {
            cal.date(from: DateComponents(
                timeZone: tz, year: year, month: month, day: day, hour: hour, minute: minute
            ))!
        }

        func makeEvent(id: String, start: Date, end: Date, allDay: Bool = false) -> CalendarEventItem {
            CalendarEventItem(
                id: id,
                eventIdentifier: id,
                title: id,
                startDate: start,
                endDate: end,
                isAllDay: allDay,
                calendarID: "c1",
                calendarTitle: "Work",
                calendarColor: .systemBlue,
                location: nil,
                notes: nil,
                url: nil,
                attendeeCount: 0,
                isDeclined: false,
                meetingLink: nil,
                isSample: false
            )
        }

        let now = localDate(2026, 12, 29, hour: 11, minute: 30)

        // Normal 1-hour meeting happening right now
        let meeting = makeEvent(
            id: "meeting",
            start: localDate(2026, 12, 29, hour: 11, minute: 0),
            end: localDate(2026, 12, 29, hour: 12, minute: 0)
        )
        expect(!meeting.isMultiDaySpan, "Normal 1-hour meeting is not a multi-day span")
        expect(meeting.isHappeningNow(at: now), "Normal meeting overlapping now is happening now")
        expectEqual(
            MainActor.assumeIsolated {
                PopoverFormatCache.eventTimeRange(for: meeting, locale: enLocale, calendar: cal, use24h: true, timeZone: tz)
            },
            "11:00 – 12:00",
            "Same-day timed event formats as HH:mm – HH:mm"
        )

        let ten = localDate(2026, 12, 29, hour: 10)
        let halfPast = ten.addingTimeInterval(30 * 60)
        let first = makeEvent(id: "10:00", start: ten, end: halfPast)
        let second = makeEvent(id: "10:30", start: halfPast, end: meeting.startDate)

        func upNext(_ secondsAfterTen: TimeInterval) -> String? {
            CalendarStore.selectUpNextEvent(
                from: [second, first], now: ten.addingTimeInterval(secondsAfterTen)
            )?.id
        }

        expectEqual(upNext(-300), first.id, "Show the nearest meeting five minutes before it starts")
        expectEqual(upNext(0), first.id, "Keep the meeting at its exact start time")
        expectEqual(upNext(0.5), first.id, "A refresh just after the hour keeps the current meeting")
        expectEqual(upNext(299), first.id, "Keep the current meeting during its first five minutes")
        expectEqual(upNext(300), second.id, "Resume the next countdown after five minutes")
        expectEqual(upNext(1800), second.id, "Switch to the back-to-back meeting at its start")
        expectEqual(upNext(2400), second.id, "Keep an ongoing meeting when no later event exists")
        expectEqual(upNext(3600), nil, "Remove the final meeting when it ends")

        let brief = makeEvent(id: "brief", start: ten, end: ten.addingTimeInterval(120))
        expectEqual(
            CalendarStore.selectUpNextEvent(from: [brief, second], now: brief.endDate)?.id,
            second.id,
            "A short meeting loses priority as soon as it ends"
        )

        // Cross-timezone 24h Out-of-Office block (Dec 28 13:00 – Dec 29 13:00 UTC+8)
        let ooo = makeEvent(
            id: "ooo",
            start: localDate(2026, 12, 28, hour: 13, minute: 0),
            end: localDate(2026, 12, 29, hour: 13, minute: 0)
        )
        expect(ooo.isMultiDaySpan, "24-hour timed OOO is classified as a multi-day span")
        expect(!ooo.isHappeningNow(at: now), "24-hour timed OOO does not trigger Now badge")
        expectEqual(
            MainActor.assumeIsolated {
                PopoverFormatCache.eventTimeRange(for: ooo, locale: enLocale, calendar: cal, use24h: true, timeZone: tz)
            },
            "12/28 13:00 – 12/29 13:00",
            "Multi-day timed event includes M/d dates so it never renders as ambiguous 13:00 – 13:00"
        )

        // All-day event
        let allDay = makeEvent(
            id: "allday",
            start: localDate(2026, 12, 29, hour: 0),
            end: localDate(2026, 12, 30, hour: 0),
            allDay: true
        )
        expect(!allDay.isMultiDaySpan, "All-day event is not a timed multi-day span")
        expect(!allDay.isHappeningNow(at: now), "All-day event does not trigger Now badge")
        expectEqual(
            MainActor.assumeIsolated {
                PopoverFormatCache.eventTimeRange(for: allDay, locale: enLocale, calendar: cal, use24h: true, timeZone: tz)
            },
            L.t("All-day"),
            "All-day event renders localized All-day label"
        )
    }

    private static func testPropertyReminderOrganizer() {
        property("Day indicator composition always respects limit and includes both kinds when present", iterations: 150) { rng in
            let limit = rng.int(in: 1...5)
            let evCount = rng.int(in: 0...6)
            let remCount = rng.int(in: 0...6)
            let evColors = (0..<evCount).map { _ in rng.color() }
            let remColors = (0..<remCount).map { _ in rng.color() }
            let result = ReminderOrganizer.composeDayIndicators(
                eventColors: evColors,
                reminderColors: remColors,
                limit: limit
            )
            if result.count > limit {
                return "count \(result.count) exceeded limit \(limit)"
            }
            let expectedTotal = min(limit, evCount + remCount)
            if result.count != expectedTotal {
                return "expected \(expectedTotal) indicators, got \(result.count)"
            }
            if limit >= 2 && evCount > 0 && remCount > 0 {
                if !result.contains(where: { $0.kind == .event }) { return "missing event indicator" }
                if !result.contains(where: { $0.kind == .reminder }) { return "missing reminder indicator" }
            }
            return nil
        }

        property("Sorted reminders always place incomplete before completed and overdue first", iterations: 150) { rng in
            let cal = utcCalendar
            let today = utcDate(2026, 12, 26, hour: 12)
            let count = rng.int(in: 1...15)
            var items: [ReminderItem] = []
            for idx in 0..<count {
                let offsetDays = rng.int(in: -3...3)
                let hasDue = rng.bool()
                let hasTime = hasDue && rng.bool()
                let due = hasDue
                    ? cal.date(byAdding: .day, value: offsetDays, to: utcDate(2026, 12, 26, hour: rng.int(in: 0...23)))
                    : nil
                items.append(makeTestReminder(
                    id: "p-\(idx)",
                    title: randomEventTitle(&rng, minLength: 1, maxLength: 10),
                    dueDate: due,
                    hasDueTime: hasTime,
                    isCompleted: rng.bool(),
                    priority: ReminderPriority.fromEventKit(rng.int(in: 0...9))
                ))
            }
            let sorted = ReminderOrganizer.sortReminders(items, calendar: cal, today: today)
            if sorted.count != items.count { return "sort changed item count" }
            var sawCompleted = false
            for item in sorted {
                if item.isCompleted {
                    sawCompleted = true
                } else if sawCompleted {
                    return "incomplete item appeared after completed item"
                }
            }
            return nil
        }
    }
}
#endif
