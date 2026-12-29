import AppKit
import CoreText
import Foundation

enum MenuBarIconStyle: String, CaseIterable, Identifiable, Codable {
    case none
    case calendarSymbol
    case dynamicDateBadge

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .none: return "None"
        case .calendarSymbol: return "Calendar Icon"
        case .dynamicDateBadge: return "Dynamic Date Badge"
        }
    }
}

enum MenuBarDateFormatStyle: String, CaseIterable, Identifiable, Codable {
    case monthDayShort   // Localized short month + day (e.g. Dec 22)
    case slashMonthDay   // 12/22
    case isoDate         // 2026-12-22
    case monthDayNumeric // 12-22

    var id: String { rawValue }

    func sample(for date: Date, locale: Locale) -> String {
        let f = DateFormatter()
        f.locale = locale
        switch self {
        case .monthDayShort:
            f.setLocalizedDateFormatFromTemplate("MMMd")
        case .slashMonthDay:
            f.dateFormat = "M/d"
        case .isoDate:
            f.dateFormat = "yyyy-MM-dd"
        case .monthDayNumeric:
            f.dateFormat = "MM-dd"
        }
        return f.string(from: date)
    }
}

enum WeekdayStyle: String, CaseIterable, Identifiable, Codable {
    case short // e.g. Tue
    case full  // e.g. Tuesday

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .short: return "Short"
        case .full: return "Full"
        }
    }
}

struct MenuBarConfig: Equatable, Sendable {
    var iconStyle: MenuBarIconStyle = .calendarSymbol
    var showDate: Bool = true
    var dateFormatStyle: MenuBarDateFormatStyle = .monthDayShort
    var showWeekday: Bool = true
    var weekdayStyle: WeekdayStyle = .short
    var showWeekNumber: Bool = false
    var showTime: Bool = true
    var use24HourClock: Bool = true
    var showAMPM: Bool = true
    var showSeconds: Bool = false
    var useMonospacedDigits: Bool = true
    var customFormat: String = ""
    var showNextEvent: Bool = false
    var nextEventMaxLength: Int = 22
    var showLunarDate: Bool = false
}

struct NextEventMenuBarSummary: Equatable, Sendable {
    let title: String
    let startDate: Date
    let endDate: Date
}

enum MenuBarFormatter {
    static func formatTitle(
        date: Date,
        config: MenuBarConfig,
        locale: Locale = .current,
        calendar: Calendar = Calendar(identifier: .gregorian),
        nextEvent: NextEventMenuBarSummary? = nil,
        annotation: String? = nil
    ) -> String {
        let custom = config.customFormat.trimmingCharacters(in: .whitespacesAndNewlines)
        var core: String

        if !custom.isEmpty {
            let df = DateFormatter()
            df.locale = locale
            df.calendar = calendar
            df.dateFormat = custom
            core = df.string(from: date)
            if config.showLunarDate, let annotation, !annotation.isEmpty {
                core = "\(core)  ·  \(annotation)"
            }
        } else {
            var parts: [String] = []

            if config.showWeekNumber {
                var isoCal = calendar
                isoCal.firstWeekday = 2
                isoCal.minimumDaysInFirstWeek = 4
                let week = isoCal.component(.weekOfYear, from: date)
                if locale.identifier.lowercased().hasPrefix("zh") {
                    parts.append("第\(week)周")
                } else {
                    parts.append("W\(week)")
                }
            }

            if config.showWeekday {
                let df = DateFormatter()
                df.locale = locale
                df.calendar = calendar
                df.dateFormat = config.weekdayStyle == .short ? "EEE" : "EEEE"
                parts.append(df.string(from: date))
            }

            if config.showDate {
                parts.append(config.dateFormatStyle.sample(for: date, locale: locale))
            }

            if config.showTime {
                let df = DateFormatter()
                df.locale = locale
                df.calendar = calendar
                if config.use24HourClock {
                    df.dateFormat = config.showSeconds ? "HH:mm:ss" : "HH:mm"
                } else {
                    let base = config.showSeconds ? "h:mm:ss" : "h:mm"
                    df.dateFormat = config.showAMPM ? "\(base) a" : base
                }
                parts.append(df.string(from: date))
            }

            if config.showLunarDate, let annotation, !annotation.isEmpty {
                parts.append(annotation)
            }

            core = parts.joined(separator: " ")
        }

        if config.showNextEvent, let next = nextEvent {
            let snippet = formatNextEventSnippet(next, now: date, maxLength: config.nextEventMaxLength, locale: locale)
            if !snippet.isEmpty {
                core = core.isEmpty ? snippet : "\(core)  ·  \(snippet)"
            }
        }

        return core
    }

    static func formatNextEventSnippet(
        _ event: NextEventMenuBarSummary,
        now: Date,
        maxLength: Int,
        locale: Locale
    ) -> String {
        let clampedMax = max(8, min(50, maxLength))
        let trimmed = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title: String
        if trimmed.count > clampedMax {
            title = String(trimmed.prefix(clampedMax - 1)) + "…"
        } else {
            title = trimmed
        }

        let isZH = locale.identifier.lowercased().hasPrefix("zh")
        if event.startDate <= now && event.endDate > now {
            let remainMin = max(1, Int(ceil(event.endDate.timeIntervalSince(now) / 60)))
            return isZH ? "\(title) (剩\(remainMin)m)" : "\(title) (\(remainMin)m left)"
        } else {
            let minutes = max(1, Int(ceil(event.startDate.timeIntervalSince(now) / 60)))
            if minutes < 60 {
                return isZH ? "\(title) \(minutes)m后" : "\(title) in \(minutes)m"
            } else {
                let hrs = minutes / 60
                let mins = minutes % 60
                if mins == 0 {
                    return isZH ? "\(title) \(hrs)h后" : "\(title) in \(hrs)h"
                }
                return isZH ? "\(title) \(hrs)h\(mins)m后" : "\(title) in \(hrs)h\(mins)m"
            }
        }
    }

    /// Render a crisp template icon for the menu bar.
    @MainActor
    static func menuBarIcon(style: MenuBarIconStyle, date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> NSImage? {
        switch style {
        case .none:
            return nil
        case .calendarSymbol:
            let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
            let img = NSImage(systemSymbolName: "calendar", accessibilityDescription: "Kalo")?
                .withSymbolConfiguration(cfg)
            img?.isTemplate = true
            return img
        case .dynamicDateBadge:
            let day = calendar.component(.day, from: date)
            return renderDynamicDayBadge(day: day)
        }
    }

    @MainActor
    private static func renderDynamicDayBadge(day: Int) -> NSImage {
        let size = NSSize(width: 20, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            // 18×13.5 rounded rect with 1.25pt stroke leaves 16.75×12.25 inner space,
            // giving ~2.6pt equal padding on all four sides around a 9.5pt bold two-digit day.
            let box = NSRect(x: 1, y: 1.25, width: rect.width - 2, height: rect.height - 2.5)
            let path = NSBezierPath(roundedRect: box, xRadius: 3.2, yRadius: 3.2)
            NSColor.black.setStroke()
            path.lineWidth = 1.25
            path.stroke()

            // Center the digit ink optically using CoreText glyph path bounds
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .bold),
                .foregroundColor: NSColor.black,
            ]
            let attrStr = NSAttributedString(string: "\(day)", attributes: attrs)
            let line = CTLineCreateWithAttributedString(attrStr)
            let glyphBounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)

            if let ctx = NSGraphicsContext.current?.cgContext {
                ctx.saveGState()
                ctx.textMatrix = .identity
                ctx.textPosition = CGPoint(
                    x: box.midX - glyphBounds.midX,
                    y: box.midY - glyphBounds.midY
                )
                CTLineDraw(line, ctx)
                ctx.restoreGState()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
