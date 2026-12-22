#if KALO_DEV
import Foundation

enum SelfTest {
    private static var passed = 0
    private static var failed = 0

    static func run() -> Bool {
        passed = 0
        failed = 0

        testMenuBarFormatter()
        testMeetingLinkParser()
        testCalendarGridBuilder()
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
