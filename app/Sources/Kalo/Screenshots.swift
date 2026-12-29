#if KALO_DEV
import AppKit
import SwiftUI

/// Renders high-DPI Dark-mode documentation screenshots directly from Kalo's live SwiftUI views.
@MainActor
enum ScreenshotGenerator {
    static func generate(into directoryPath: String) -> Bool {
        let dir = URL(fileURLWithPath: directoryPath, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            fputs("✗ Failed to create screenshot directory: \(error.localizedDescription)\n", stderr)
            return false
        }

        // Boot AppKit off-screen in Dark appearance and load AppIcon for Settings branding.
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let dark = NSAppearance(named: .darkAqua)
        app.appearance = dark

        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let iconPath = cwd.appendingPathComponent("app/Resources/AppIcon.icns")
        if let icon = NSImage(contentsOf: iconPath) {
            app.applicationIconImage = icon
        }

        let backdropPath = cwd.appendingPathComponent("app/scripts/assets/backdrop.jpg")
        let wallpaper = NSImage(contentsOf: backdropPath)
        if wallpaper == nil {
            fputs("⚠ Backdrop image not found at \(backdropPath.path); falling back to gradient\n", stderr)
        }

        // Use an ephemeral UserDefaults suite so we never touch the user's real settings.
        let suiteName = "com.godruoyi.kalo.screenshots.\(UUID().uuidString)"
        let ephemeralDefaults = UserDefaults(suiteName: suiteName)!
        defer { ephemeralDefaults.removePersistentDomain(forName: suiteName) }

        let settings = Settings(defaults: ephemeralDefaults)
        let screenshotLang = ProcessInfo.processInfo.environment["KALO_SCREENSHOT_LANG"] ?? "en"
        settings.uiLanguage = screenshotLang
        settings.appearance = .dark
        settings.iconStyle = .none
        settings.showDate = true
        settings.showWeekday = true
        settings.showWeekNumber = false
        settings.showTime = true
        settings.use24HourClock = true
        settings.showSeconds = false
        settings.showNextEventInMenuBar = false
        settings.showCalendarWeekNumbers = false
        settings.holidayRegions = [.cn, .us, .jp]
        settings.showTraditionalFestivals = true
        let hideLunar = ProcessInfo.processInfo.environment["KALO_SCREENSHOT_HIDE_LUNAR"] == "1"
        settings.showLunarCalendar = !hideLunar
        settings.showSolarTerms = !hideLunar
        settings.showEventsInPopover = true
        settings.eventListStyle = .grouped
        settings.showWorldClocks = true
        settings.showRemindersInPopover = false
        settings.useSampleEvents = false
        settings.remindersEnabled = true
        settings.reminderStyle = .floatingCard
        settings.reminderLeadMinutes = .two
        settings.remindOnlyWithMeetingLink = true
        settings.reminderSoundEnabled = true
        settings.worldClocks = [
            WorldClockItem(timeZoneIdentifier: "Asia/Tokyo", customName: "Tokyo"),
            WorldClockItem(timeZoneIdentifier: "Europe/London", customName: "London"),
            WorldClockItem(timeZoneIdentifier: "America/New_York", customName: "New York"),
        ]

        let now: Date = {
            if let raw = ProcessInfo.processInfo.environment["KALO_SCREENSHOT_REFERENCE_DATE"] {
                let f = DateFormatter()
                f.calendar = Calendar(identifier: .gregorian)
                f.locale = Locale(identifier: "en_US_POSIX")
                f.timeZone = .current
                f.dateFormat = "yyyy-MM-dd"
                if let date = f.date(from: raw) {
                    return Calendar(identifier: .gregorian).date(bySettingHour: 10, minute: 30, second: 0, of: date) ?? date
                }
            }
            var comps = DateComponents(year: 2027, month: 1, day: 1, hour: 10, minute: 30, second: 0)
            comps.timeZone = .current
            return Calendar(identifier: .gregorian).date(from: comps) ?? Date()
        }()
        let store = CalendarStore.shared
        store.loadScreenshotDemoData(referenceDate: now)
        let reminderStore = ReminderStore.shared
        reminderStore.loadScreenshotDemoData(referenceDate: now)
        // Re-apply screenshot language after lazy singletons initialize so `L.current` stays synced.
        L.current = screenshotLang

        // Give the holiday feed a brief chance to load so screenshots can show statutory holidays.
        let referenceYear = Calendar(identifier: .gregorian).component(.year, from: now)
        HolidayStore.shared.refresh(years: [referenceYear, referenceYear + 1])
        RunLoop.main.run(until: Date().addingTimeInterval(2.5))

        // 1. Menu Bar & Popover — Calendar, World Holidays & World Clocks (Dark)
        // Measure live PopoverView height so dynamic rows (holiday strip, lunar dates, world clocks)
        // never overflow the canvas and push the top menu bar off-screen.
        // Unified canvas width (860pt / 1720px @2x) across every documentation screenshot so all
        // images align flush in README.md and render UI elements at an identical physical scale.
        let unifiedWidth: CGFloat = 860
        let menuBarHeight: CGFloat = 36
        let bottomWallpaperMargin: CGFloat = 18

        func popoverCanvasHeight(for popover: PopoverView) -> CGFloat {
            let measured = measureHeight(of: popover, width: Design.popoverWidth)
            return max(
                730,
                ceil(
                    menuBarHeight
                        + PopoverChromeMetrics.menuBarGap
                        + measured
                        + PopoverChromeMetrics.shadowPadding
                        + bottomWallpaperMargin
                )
            )
        }

        let heroPopover = PopoverView(
            settings: settings,
            store: store,
            reminderStore: reminderStore,
            onOpenSettings: {},
            onClosePopover: {},
            onQuit: {},
            fixedNow: now
        )
        let popoverScene = PopoverScreenshotScene(
            settings: settings,
            store: store,
            reminderStore: reminderStore,
            now: now,
            wallpaper: wallpaper
        )
        guard render(
            view: popoverScene,
            size: CGSize(width: unifiedWidth, height: popoverCanvasHeight(for: heroPopover)),
            to: dir.appendingPathComponent("popover-dark.png")
        ) else {
            return false
        }

        // 2. Popover — Soft Style Showcase (Light & Dark side-by-side)
        let softLightSuite = "com.godruoyi.kalo.screenshots.softlight.\(UUID().uuidString)"
        let softLightDefaults = UserDefaults(suiteName: softLightSuite)!
        defer { softLightDefaults.removePersistentDomain(forName: softLightSuite) }
        let softLightSettings = Settings(defaults: softLightDefaults)
        softLightSettings.uiLanguage = settings.uiLanguage
        softLightSettings.appearance = .light
        softLightSettings.popoverStyle = .soft
        softLightSettings.iconStyle = settings.iconStyle
        softLightSettings.showDate = settings.showDate
        softLightSettings.showWeekday = settings.showWeekday
        softLightSettings.showWeekNumber = settings.showWeekNumber
        softLightSettings.showTime = settings.showTime
        softLightSettings.use24HourClock = settings.use24HourClock
        softLightSettings.showSeconds = settings.showSeconds
        softLightSettings.showNextEventInMenuBar = settings.showNextEventInMenuBar
        softLightSettings.showCalendarWeekNumbers = settings.showCalendarWeekNumbers
        softLightSettings.holidayRegions = settings.holidayRegions
        softLightSettings.showTraditionalFestivals = settings.showTraditionalFestivals
        softLightSettings.showLunarCalendar = settings.showLunarCalendar
        softLightSettings.showSolarTerms = settings.showSolarTerms
        softLightSettings.showEventsInPopover = settings.showEventsInPopover
        softLightSettings.eventListStyle = settings.eventListStyle
        softLightSettings.showWorldClocks = settings.showWorldClocks
        softLightSettings.showRemindersInPopover = false
        softLightSettings.useSampleEvents = false
        softLightSettings.worldClocks = settings.worldClocks

        settings.popoverStyle = .soft
        let softLightPopover = PopoverView(
            settings: softLightSettings,
            store: store,
            reminderStore: reminderStore,
            onOpenSettings: {},
            onClosePopover: {},
            onQuit: {},
            fixedNow: now
        )
        let softDarkPopover = PopoverView(
            settings: settings,
            store: store,
            reminderStore: reminderStore,
            onOpenSettings: {},
            onClosePopover: {},
            onQuit: {},
            fixedNow: now
        )
        let softMeasured = max(
            measureHeight(of: softLightPopover, width: Design.popoverWidth, dark: false),
            measureHeight(of: softDarkPopover, width: Design.popoverWidth, dark: true)
        )
        let softCanvasHeight = max(
            730,
            ceil(
                menuBarHeight
                    + PopoverChromeMetrics.menuBarGap
                    + softMeasured
                    + PopoverChromeMetrics.shadowPadding
                    + bottomWallpaperMargin
            )
        )
        let softShowcaseScene = SoftStyleShowcaseScene(
            lightSettings: softLightSettings,
            darkSettings: settings,
            store: store,
            reminderStore: reminderStore,
            now: now,
            wallpaper: wallpaper
        )
        guard render(
            view: softShowcaseScene,
            size: CGSize(width: unifiedWidth, height: softCanvasHeight),
            to: dir.appendingPathComponent("popover-soft.png")
        ) else {
            return false
        }
        settings.popoverStyle = .classic

        // 3. Popover with Apple Reminders Merged Timeline & Calendar Rings (Dark)
        settings.showRemindersInPopover = true
        settings.remindersLayout = .merged
        settings.showOverdueRemindersOnToday = true
        settings.showReminderIndicatorsInCalendar = true
        let remindersPopover = PopoverView(
            settings: settings,
            store: store,
            reminderStore: reminderStore,
            onOpenSettings: {},
            onClosePopover: {},
            onQuit: {},
            fixedNow: now
        )
        let remindersPopoverScene = PopoverScreenshotScene(
            settings: settings,
            store: store,
            reminderStore: reminderStore,
            now: now,
            wallpaper: wallpaper
        )
        guard render(
            view: remindersPopoverScene,
            size: CGSize(width: unifiedWidth, height: popoverCanvasHeight(for: remindersPopover)),
            to: dir.appendingPathComponent("popover-reminders-dark.png")
        ) else {
            return false
        }

        // 3. Floating Pre-Meeting Alert Card (Dark)
        let alertEvent = CalendarEventItem(
            id: "alert-demo",
            eventIdentifier: "alert-demo",
            title: "Daily Standup & Sync",
            startDate: now.addingTimeInterval(105),
            endDate: now.addingTimeInterval(105 + 30 * 60),
            isAllDay: false,
            calendarID: "demo-work",
            calendarTitle: "Work",
            calendarColor: .systemBlue,
            location: "https://meet.google.com/abc-defg-hij",
            notes: nil,
            url: nil,
            attendeeCount: 6,
            isDeclined: false,
            meetingLink: MeetingLinkParser.extract(url: nil, location: "https://meet.google.com/abc-defg-hij", notes: nil),
            isSample: false
        )
        let alertScene = AlertScreenshotScene(event: alertEvent, settings: settings, now: now, wallpaper: wallpaper)
        guard render(view: alertScene, size: CGSize(width: unifiedWidth, height: 300), to: dir.appendingPathComponent("meeting-alert-dark.png")) else {
            return false
        }

        // 4. Settings Tabs (Dark)
        let settingsTabs: [(SettingsTab, String)] = [
            (.menuBar, "settings-menubar-dark.png"),
            (.calendar, "settings-calendar-dark.png"),
            (.holidays, "settings-holidays-dark.png"),
            (.reminders, "settings-reminders-dark.png"),
            (.worldClocks, "settings-worldclocks-dark.png"),
        ]
        for (tab, filename) in settingsTabs {
            let scene = SettingsScreenshotScene(
                settings: settings,
                store: store,
                reminderStore: reminderStore,
                tab: tab,
                now: now,
                wallpaper: wallpaper
            )
            guard render(view: scene, size: CGSize(width: unifiedWidth, height: 650), to: dir.appendingPathComponent(filename)) else {
                return false
            }
        }

        print("✓ Generated \(4 + settingsTabs.count) documentation screenshots in \(dir.path)")
        return true
    }

    /// Renders classic/soft popovers in light and dark for side-by-side visual comparison.
    static func generateStyleComparison(into directoryPath: String) -> Bool {
        let dir = URL(fileURLWithPath: directoryPath, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            fputs("✗ Failed to create comparison directory: \(error.localizedDescription)\n", stderr)
            return false
        }

        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let wallpaper = NSImage(contentsOf: cwd.appendingPathComponent("app/scripts/assets/backdrop.jpg"))

        let suiteName = "com.godruoyi.kalo.stylecomparison.\(UUID().uuidString)"
        let ephemeralDefaults = UserDefaults(suiteName: suiteName)!
        defer { ephemeralDefaults.removePersistentDomain(forName: suiteName) }

        let settings = Settings(defaults: ephemeralDefaults)
        settings.uiLanguage = "en"
        settings.iconStyle = .none
        settings.showDate = true
        settings.showWeekday = true
        settings.showWeekNumber = false
        settings.showTime = true
        settings.use24HourClock = true
        settings.showSeconds = false
        settings.showNextEventInMenuBar = false
        settings.showCalendarWeekNumbers = false
        settings.holidayRegions = [.cn, .us, .jp]
        settings.showTraditionalFestivals = true
        settings.showLunarCalendar = true
        settings.showSolarTerms = true
        settings.showEventsInPopover = true
        settings.eventListStyle = .grouped
        settings.showWorldClocks = true
        settings.showRemindersInPopover = false
        settings.useSampleEvents = false
        settings.worldClocks = [
            WorldClockItem(timeZoneIdentifier: "Asia/Tokyo", customName: "Tokyo"),
            WorldClockItem(timeZoneIdentifier: "Europe/London", customName: "London"),
            WorldClockItem(timeZoneIdentifier: "America/New_York", customName: "New York"),
        ]

        // Align with the reference video's Friday, December 25, 2026.
        var comps = DateComponents(year: 2026, month: 12, day: 25, hour: 10, minute: 30, second: 0)
        comps.timeZone = .current
        let now = Calendar(identifier: .gregorian).date(from: comps) ?? Date()

        let store = CalendarStore.shared
        store.loadScreenshotDemoData(referenceDate: now)
        let reminderStore = ReminderStore.shared
        reminderStore.loadScreenshotDemoData(referenceDate: now)
        L.current = "en"

        HolidayStore.shared.refresh(years: [2026, 2027])
        RunLoop.main.run(until: Date().addingTimeInterval(2.5))

        let canvasWidth = Design.popoverWidth + PopoverChromeMetrics.shadowPadding * 2
        let variants: [(PopoverStyle, Bool, String)] = [
            (.classic, false, "classic-light.png"),
            (.classic, true, "classic-dark.png"),
            (.soft, false, "soft-light.png"),
            (.soft, true, "soft-dark.png"),
        ]

        for (style, dark, filename) in variants {
            settings.popoverStyle = style
            settings.appearance = dark ? .dark : .light
            let popover = PopoverView(
                settings: settings,
                store: store,
                reminderStore: reminderStore,
                onOpenSettings: {},
                onClosePopover: {},
                onQuit: {},
                fixedNow: now
            )
            let measured = measureHeight(of: popover, width: Design.popoverWidth, dark: dark)
            let canvasHeight = measured + PopoverChromeMetrics.shadowPadding * 2
            let scene = StyleComparisonScene(
                settings: settings,
                store: store,
                reminderStore: reminderStore,
                now: now,
                dark: dark
            )
            guard render(
                view: scene,
                size: CGSize(width: canvasWidth, height: canvasHeight),
                to: dir.appendingPathComponent(filename),
                dark: dark
            ) else {
                return false
            }
        }

        settings.popoverStyle = .soft
        for dark in [false, true] {
            settings.appearance = dark ? .dark : .light
            let scene = SettingsScreenshotScene(
                settings: settings,
                store: store,
                reminderStore: reminderStore,
                tab: .general,
                now: now,
                wallpaper: wallpaper
            )
            guard render(
                view: scene,
                size: CGSize(width: 860, height: 650),
                to: dir.appendingPathComponent(dark ? "settings-general-dark.png" : "settings-general-light.png"),
                dark: dark
            ) else {
                return false
            }
        }

        print("✓ Generated style comparison screenshots in \(dir.path)")
        return true
    }

    private final class ActiveRenderWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
        override var canBecomeKey: Bool { true }
    }

    private static func measureHeight<V: View>(of view: V, width: CGFloat, dark: Bool = true) -> CGFloat {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let constrained = view
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true)
            .preferredColorScheme(dark ? .dark : .light)
            .environment(\.controlActiveState, .key)
        let hosting = NSHostingView(rootView: constrained)
        hosting.appearance = appearance
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: 2000)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        hosting.layoutSubtreeIfNeeded()
        return hosting.fittingSize.height
    }

    private static func render<V: View>(view: V, size: CGSize, to url: URL, scale: CGFloat = 2.0, dark: Bool = true) -> Bool {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let framed = view
            .frame(width: size.width, height: size.height, alignment: .top)
            .preferredColorScheme(dark ? .dark : .light)
            .environment(\.controlActiveState, .key)

        let hosting = NSHostingView(rootView: framed)
        hosting.appearance = appearance
        hosting.frame = NSRect(origin: .zero, size: size)

        let window = ActiveRenderWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = appearance
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = hosting
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()

        // Pump the run loop briefly so SwiftUI state & AppKit representables settle before rasterization.
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        hosting.layoutSubtreeIfNeeded()

        let pixelW = Int(size.width * scale)
        let pixelH = Int(size.height * scale)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            fputs("✗ Failed to allocate bitmap for \(url.lastPathComponent)\n", stderr)
            return false
        }
        rep.size = size

        NSGraphicsContext.saveGraphicsState()
        if let appearance {
            appearance.performAsCurrentDrawingAppearance {
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
            }
        } else {
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
        }
        NSGraphicsContext.restoreGraphicsState()

        guard let png = rep.representation(using: .png, properties: [:]) else {
            fputs("✗ Failed to encode PNG for \(url.lastPathComponent)\n", stderr)
            return false
        }
        do {
            try png.write(to: url)
            print("   ✓ \(url.lastPathComponent) (\(pixelW)x\(pixelH))")
            return true
        } catch {
            fputs("✗ Failed to write \(url.path): \(error.localizedDescription)\n", stderr)
            return false
        }
    }
}

// MARK: - Presentation Backdrops

private struct WallpaperBackdrop: View {
    let wallpaper: NSImage?

    var body: some View {
        GeometryReader { geo in
            if let wallpaper {
                Image(nsImage: wallpaper)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            } else {
                LinearGradient(
                    colors: [
                        Color(hex: 0x39254F),
                        Color(hex: 0x7A476E),
                        Color(hex: 0xE5A58C),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }
}

/// Seamless macOS menu bar sitting directly on the wallpaper with standard system icons and Kalo's date/time.
private struct SeamlessMenuBarStrip: View {
    let settings: Settings
    let now: Date
    var highlightKalo: Bool = true

    var body: some View {
        let title = MenuBarFormatter.formatTitle(
            date: now,
            config: settings.menuBarConfig,
            locale: settings.effectiveLocale,
            calendar: settings.effectiveCalendar,
            nextEvent: nil
        )

        HStack(spacing: 14) {
            Spacer()

            Group {
                Image(systemName: "battery.100")
                    .font(.system(size: 13.5, weight: .regular))
                Image(systemName: "wifi")
                    .font(.system(size: 12, weight: .medium))
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                Image(systemName: "switch.2")
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(.white.opacity(0.92))
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)

            Text(title)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.96))
                .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(highlightKalo ? Color.white.opacity(0.16) : Color.clear)
                )
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .frame(height: 36)
    }
}

/// Hosts a SwiftUI subtree inside an `NSHostingView` with an explicit `NSAppearance`
/// so dynamic `NSColor(name:)` tokens resolve to Light or Dark independently within one scene.
private struct AppearancePinnedView<Content: View>: NSViewRepresentable {
    let dark: Bool
    let content: Content

    func makeNSView(context: Context) -> NSHostingView<Content> {
        let hosting = NSHostingView(rootView: content)
        hosting.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        return hosting
    }

    func updateNSView(_ nsView: NSHostingView<Content>, context: Context) {
        nsView.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        nsView.rootView = content
    }
}

private struct SoftStyleShowcaseScene: View {
    let lightSettings: Settings
    let darkSettings: Settings
    let store: CalendarStore
    let reminderStore: ReminderStore
    let now: Date
    let wallpaper: NSImage?

    var body: some View {
        ZStack(alignment: .top) {
            WallpaperBackdrop(wallpaper: wallpaper)

            VStack(alignment: .trailing, spacing: 0) {
                SeamlessMenuBarStrip(settings: darkSettings, now: now, highlightKalo: true)

                HStack(alignment: .top, spacing: 28) {
                    softPanel(settings: lightSettings, dark: false)
                    softPanel(settings: darkSettings, dark: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, PopoverChromeMetrics.menuBarGap - PopoverChromeMetrics.shadowPadding)
            }
        }
    }

    private func softPanel(settings: Settings, dark: Bool) -> some View {
        AppearancePinnedView(
            dark: dark,
            content: PopoverChromeView(
                settings: settings,
                cornerRadius: PopoverChromeMetrics.cornerRadius,
                shadowPadding: PopoverChromeMetrics.shadowPadding,
                content: SoftPopoverView(
                    settings: settings,
                    store: store,
                    reminderStore: reminderStore,
                    onOpenSettings: {},
                    onClosePopover: {},
                    onQuit: {},
                    fixedNow: now
                )
            )
            .preferredColorScheme(dark ? .dark : .light)
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.controlActiveState, .key)
        )
        .fixedSize()
    }
}

private struct PopoverScreenshotScene: View {
    let settings: Settings
    let store: CalendarStore
    let reminderStore: ReminderStore
    let now: Date
    let wallpaper: NSImage?

    var body: some View {
        ZStack(alignment: .top) {
            WallpaperBackdrop(wallpaper: wallpaper)

            VStack(alignment: .trailing, spacing: 0) {
                SeamlessMenuBarStrip(settings: settings, now: now, highlightKalo: true)

                PopoverChromeView(
                    settings: settings,
                    cornerRadius: PopoverChromeMetrics.cornerRadius,
                    shadowPadding: PopoverChromeMetrics.shadowPadding,
                    content: AnyView(
                        PopoverView(
                            settings: settings,
                            store: store,
                            reminderStore: reminderStore,
                            onOpenSettings: {},
                            onClosePopover: {},
                            onQuit: {},
                            fixedNow: now
                        )
                    )
                )
                .padding(.top, -(PopoverChromeMetrics.shadowPadding - PopoverChromeMetrics.menuBarGap))
                .frame(
                    width: Design.popoverWidth + PopoverChromeMetrics.shadowPadding * 2,
                    alignment: .trailing
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct StyleComparisonScene: View {
    let settings: Settings
    let store: CalendarStore
    let reminderStore: ReminderStore
    let now: Date
    let dark: Bool

    var body: some View {
        ZStack {
            if dark {
                LinearGradient(
                    colors: [Color(hex: 0x232326), Color(hex: 0x121214)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [Color(hex: 0xF4F7FB), Color(hex: 0xDCE4EF)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            PopoverChromeView(
                settings: settings,
                cornerRadius: PopoverChromeMetrics.cornerRadius,
                shadowPadding: PopoverChromeMetrics.shadowPadding,
                content: AnyView(
                    PopoverView(
                        settings: settings,
                        store: store,
                        reminderStore: reminderStore,
                        onOpenSettings: {},
                        onClosePopover: {},
                        onQuit: {},
                        fixedNow: now
                    )
                )
            )
        }
    }
}

private struct AlertScreenshotScene: View {
    let event: CalendarEventItem
    let settings: Settings
    let now: Date
    let wallpaper: NSImage?

    var body: some View {
        ZStack(alignment: .top) {
            WallpaperBackdrop(wallpaper: wallpaper)

            VStack(alignment: .trailing, spacing: 18) {
                SeamlessMenuBarStrip(settings: settings, now: now, highlightKalo: false)

                HStack {
                    Spacer()
                    MeetingAlertCardView(
                        event: event,
                        settings: settings,
                        onJoin: { _ in },
                        onSnooze: {},
                        onDismiss: {},
                        fixedNow: now
                    )
                    .frame(width: 340)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(Color(hex: 0x1B1A21).opacity(0.88))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
                    .padding(.trailing, 26)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct SettingsScreenshotScene: View {
    let settings: Settings
    let store: CalendarStore
    let reminderStore: ReminderStore
    let tab: SettingsTab
    let now: Date
    let wallpaper: NSImage?

    var body: some View {
        ZStack {
            WallpaperBackdrop(wallpaper: wallpaper)

            ZStack(alignment: .topLeading) {
                SettingsView(
                    settings: settings,
                    store: store,
                    reminderStore: reminderStore,
                    initialTab: tab,
                    fixedNow: now
                )
                    .frame(width: Design.settingsWidth, height: Design.settingsHeight)
                    .background(Color(hex: 0x1E1E1F))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.50), radius: 28, y: 14)

                // macOS traffic-light window controls
                HStack(spacing: 8) {
                    Circle().fill(Color(hex: 0xFF5F56)).frame(width: 12, height: 12)
                    Circle().fill(Color(hex: 0xFFBD2E)).frame(width: 12, height: 12)
                    Circle().fill(Color(hex: 0x27C93F)).frame(width: 12, height: 12)
                }
                .padding(.top, 14)
                .padding(.leading, 16)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
#endif
