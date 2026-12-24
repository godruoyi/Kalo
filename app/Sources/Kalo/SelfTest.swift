#if KALO_DEV
import AppKit
import Foundation
import SwiftUI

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
        testCalendarAnnotations()
        testHolidayData()
        testDesignAccessibility()
        testPopoverChromeShape()
        testMeetingReminderPolicy()
        testUpdater()

        print("\nSelfTest summary: \(passed) passed, \(failed) failed")
        return failed == 0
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

            // Traditional festivals
            let festivalCases: [(Int, Int, Int, String)] = [
                    (2025, 2, 12, "元宵节"),
                (2025, 3, 1, "龙抬头"),
                (2025, 5, 31, "端午节"),
                (2025, 8, 29, "七夕节"),
                (2025, 9, 6, "中元节"),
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

        private static func testCalendarAnnotations() {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(secondsFromGMT: 0)!

            let holidays: [String: HolidayDay] = [
                "2025-01-01": HolidayDay(name: "元旦", date: "2025-01-01", isOffDay: true),
                "2025-01-26": HolidayDay(name: "春节", date: "2025-01-26", isOffDay: false),
                "2025-01-28": HolidayDay(name: "春节", date: "2025-01-28", isOffDay: true),
                "2025-04-04": HolidayDay(name: "清明节", date: "2025-04-04", isOffDay: true),
                "2026-10-01": HolidayDay(name: "国庆节", date: "2026-10-01", isOffDay: true),
                "2026-10-02": HolidayDay(name: "国庆节", date: "2026-10-02", isOffDay: true),
            ]
            let options = CalendarAnnotationOptions(
                showLunarCalendar: true,
                showSolarTerms: true,
                showStatutoryHolidays: true,
                holidaysByDate: holidays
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
                label(2025, 1, 28), CalendarDayLabel(text: "除夕", kind: .festival),
                "Festival label for 除夕")
            expectEqual(
                label(2025, 1, 29), CalendarDayLabel(text: "春节", kind: .festival),
                "Festival label for 春节")
            expectEqual(
                label(2025, 1, 1), CalendarDayLabel(text: "元旦", kind: .holiday),
                "Holiday label for 元旦")
            expectEqual(
                label(2025, 1, 26), CalendarDayLabel(text: "廿七", kind: .lunar),
                "Adjusted workday falls back to lunar label")
            expectEqual(annotation(2025, 1, 26).badge, CalendarDayBadge.work, "Workday badge for 调休")
            expectEqual(
                label(2025, 4, 4), CalendarDayLabel(text: "清明", kind: .solarTerm),
                "Solar term beats holiday name")
            expectEqual(
                label(2025, 2, 3), CalendarDayLabel(text: "立春", kind: .solarTerm),
                "Solar term label for 立春")
            expectEqual(
                label(2025, 3, 1), CalendarDayLabel(text: "龙抬头", kind: .festival),
                "Festival label for 龙抬头")
            expectEqual(
                label(2025, 2, 5), CalendarDayLabel(text: "初八", kind: .lunar), "Lunar day label")
            expectEqual(
                label(2026, 10, 1), CalendarDayLabel(text: "国庆节", kind: .holiday),
                "First holiday day shows holiday name")
            expect(annotation(2026, 10, 1).badge == nil, "First holiday day has no rest badge")
            expectEqual(
                label(2026, 10, 2), CalendarDayLabel(text: "廿二", kind: .lunar),
                "Non-first holiday day falls back to lunar label")
            expectEqual(annotation(2026, 10, 2).badge, CalendarDayBadge.rest, "Non-first holiday day gets rest badge")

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
                showStatutoryHolidays: true,
                holidaysByDate: holidays
            )
            expectEqual(
                CalendarAnnotations.label(
                    for: fixedDate(year: 2025, month: 1, day: 28, hour: 12, minute: 0, second: 0),
                    calendar: cal,
                    options: holidaysOnly
                ),
                CalendarDayLabel(text: "春节", kind: .holiday),
                "Holiday fallback when lunar is disabled"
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

            // Summary used in heading / menu bar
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
                "Summary keeps holiday name on non-first holiday day"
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
        let centered = PopoverChromeShape(
            cornerRadius: 12,
            arrowWidth: 24,
            arrowHeight: 10,
            arrowCenterX: 160
        ).path(in: rect)
        let bounds = centered.boundingRect
        expect(abs(bounds.minX) < 0.01 && abs(bounds.maxX - 320) < 0.01, "Chrome spans the full width")
        expect(bounds.minY >= 0 && bounds.minY <= 2, "Arrow tip stays at the top edge")
        expect(abs(bounds.maxY - 200) < 0.01, "Chrome spans the full height")
        expect(centered.contains(CGPoint(x: 160, y: 2)), "Arrow tip is filled at the requested center")
        expect(!centered.contains(CGPoint(x: 40, y: 2)), "Area beside the arrow stays transparent")
        expect(!centered.contains(CGPoint(x: 1, y: 1)), "Rounded corner stays transparent")

        // Arrow is clamped inside the rounded corners for extreme offsets.
        for offset in [-500.0, 900.0] as [CGFloat] {
            let clamped = PopoverChromeShape(arrowCenterX: offset).path(in: rect).boundingRect
            expect(clamped.minX >= -0.01 && clamped.maxX <= 320.01, "Arrow offset \(offset) stays within the shape")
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
    }
}
#endif
