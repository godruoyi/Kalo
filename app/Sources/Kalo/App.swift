import AppKit
import Combine
import ServiceManagement
import SwiftUI

@main
enum Main {
    static func main() {
        let args = CommandLine.arguments

        if args.contains("--unregister-login-item") {
            do {
                try SMAppService.mainApp.unregister()
                print("Unregistered login item")
                exit(0)
            } catch {
                fputs("Failed to unregister login item: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }

        #if KALO_DEV
        if args.contains("--selftest") {
            exit(SelfTest.run() ? 0 : 1)
        }

        if let idx = args.firstIndex(of: "--icon"), idx + 1 < args.count {
            let dir = args[idx + 1]
            let ok = MainActor.assumeIsolated {
                IconGenerator.generate(into: dir)
            }
            exit(ok ? 0 : 1)
        }

        if let idx = args.firstIndex(of: "--screenshots"), idx + 1 < args.count {
            let dir = args[idx + 1]
            let ok = MainActor.assumeIsolated {
                ScreenshotGenerator.generate(into: dir)
            }
            exit(ok ? 0 : 1)
        }
        #endif

        MainActor.assumeIsolated {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let delegate = AppDelegate()
            app.delegate = delegate
            app.run()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var contextMenu: NSMenu!
    private var tickTimer: Timer?
    private var globalClickMonitor: Any?
    private var popoverLastClosedAt: TimeInterval = 0
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.info("Kalo launched")
        NSApp.appearance = Settings.shared.appearance.nsAppearance

        setupMainMenu()
        setupStatusItem()
        setupPopover()
        setupContextMenu()
        observeStateChanges()

        CalendarStore.shared.reloadAll()
        HolidayStore.shared.refreshIfNeeded(calendar: Settings.shared.effectiveCalendar)
        MeetingReminderManager.shared.configureNotificationsIfAvailable()
        if Settings.shared.remindersEnabled && Settings.shared.reminderStyle != .floatingCard {
            MeetingReminderManager.shared.requestNotificationPermissionIfNeeded()
        }
        updateStatusItem()
        startClockTimer()

        Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            Updater.shared.checkIfDue()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        tickTimer?.invalidate()
        removeGlobalClickMonitor()
    }

    // MARK: - Setup

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Kalo")
        appMenu.addItem(withTitle: L.t("Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        appMenu.addItem(withTitle: L.t("Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: L.t("Quit Kalo"), action: #selector(quitApp), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)
        NSApp.mainMenu = mainMenu
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(handleStatusBarClick(_:))
        // Open on mouseDown just like native macOS menu bar items for zero-latency feel
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.behavior = .transient
        // Instant snap-open without macOS's sluggish ~150ms fade animation
        popover.animates = false
        popover.delegate = self
        popover.appearance = Settings.shared.appearance.nsAppearance

        let rootView = PopoverView(
            settings: Settings.shared,
            store: CalendarStore.shared,
            onOpenSettings: { [weak self] in
                self?.closePopover()
                SettingsWindowController.shared.show()
            },
            onClosePopover: { [weak self] in
                self?.closePopover()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )
        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = .preferredContentSize
        popover.contentViewController = hosting
    }

    private func setupContextMenu() {
        contextMenu = NSMenu()
        rebuildContextMenu()
    }

    private func rebuildContextMenu() {
        contextMenu.removeAllItems()
        let refreshItem = NSMenuItem(title: L.t("Refresh"), action: #selector(refreshCalendars), keyEquivalent: "r")
        refreshItem.target = self
        contextMenu.addItem(refreshItem)

        let openCalItem = NSMenuItem(title: L.t("Open Calendar App"), action: #selector(openCalendarApp), keyEquivalent: "")
        openCalItem.target = self
        contextMenu.addItem(openCalItem)

        contextMenu.addItem(NSMenuItem.separator())

        let settingsItem = NSMenuItem(title: L.t("Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        contextMenu.addItem(settingsItem)

        let updateItem = NSMenuItem(title: L.t("Check for Updates…"), action: #selector(checkForUpdates), keyEquivalent: "")
        updateItem.target = self
        contextMenu.addItem(updateItem)

        contextMenu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: L.t("Quit Kalo"), action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        contextMenu.addItem(quitItem)
    }

    private func observeStateChanges() {
        Settings.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.applyAppearance()
                    self?.rebuildContextMenu()
                    self?.updateStatusItem()
                }
            }
            .store(in: &cancellables)

        CalendarStore.shared.$upNextEvent
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusItem()
            }
            .store(in: &cancellables)

        HolidayStore.shared.$holidaysByDate
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusItem()
            }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(
            forName: NSColor.systemColorsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                Settings.shared.objectWillChange.send()
                self?.updateStatusItem()
            }
        }

        NotificationCenter.default.addObserver(
            forName: .NSCalendarDayChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                CalendarStore.shared.jumpToToday()
                HolidayStore.shared.refreshIfNeeded(calendar: Settings.shared.effectiveCalendar)
                self?.updateStatusItem()
            }
        }
    }

    // MARK: - Clock Timer & Status Item Rendering

    private func startClockTimer() {
        tickTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.onClockTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private var lastEventRefreshMinute: Int = -1
    private var lastReminderCheckSlot: Int = -1

    private func onClockTick() {
        let now = Date()
        updateStatusItem(now: now)

        // Refresh up-next event once per minute so countdowns and ongoing status stay fresh
        let minute = Calendar.current.component(.minute, from: now)
        if minute != lastEventRefreshMinute {
            lastEventRefreshMinute = minute
            CalendarStore.shared.reloadAll()
        }

        // Check meeting reminders every 10 seconds
        let slot = Int(now.timeIntervalSince1970) / 10
        if slot != lastReminderCheckSlot {
            lastReminderCheckSlot = slot
            MeetingReminderManager.shared.checkUpcomingEvents(now: now)
        }
    }

    private func updateStatusItem(now: Date = Date()) {
        guard let button = statusItem.button else { return }
        let settings = Settings.shared
        let nextSummary: NextEventMenuBarSummary? = CalendarStore.shared.upNextEvent.map {
            NextEventMenuBarSummary(title: $0.title, startDate: $0.startDate, endDate: $0.endDate)
        }

        let title = MenuBarFormatter.formatTitle(
            date: now,
            config: settings.menuBarConfig,
            locale: settings.effectiveLocale,
            calendar: settings.effectiveCalendar,
            nextEvent: nextSummary,
            annotation: settings.showLunarInMenuBar
                ? CalendarAnnotations.summary(
                    for: now,
                    calendar: settings.effectiveCalendar,
                    options: settings.annotationOptions(holidaysByDate: HolidayStore.shared.holidaysByDate)
                )
                : nil
        )

        let icon = MenuBarFormatter.menuBarIcon(
            style: settings.iconStyle,
            date: now,
            calendar: settings.effectiveCalendar
        )

        // Always keep at least an icon or fallback text so the status item never becomes invisible
        if icon == nil && title.isEmpty {
            button.image = MenuBarFormatter.menuBarIcon(style: .calendarSymbol, date: now)
            button.attributedTitle = NSAttributedString(string: "")
            return
        }

        button.image = icon
        let font: NSFont = settings.useMonospacedDigits
            ? NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            : NSFont.menuBarFont(ofSize: 0)

        let displayTitle = (icon != nil && !title.isEmpty) ? " \(title)" : title
        button.attributedTitle = NSAttributedString(
            string: displayTitle,
            attributes: [.font: font]
        )
    }

    // MARK: - Actions

    @objc private func handleStatusBarClick(_ sender: Any?) {
        guard let event = NSApp.currentEvent else {
            togglePopover()
            return
        }
        if event.type == .rightMouseDown || event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            closePopover()
            if let button = statusItem.button {
                contextMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
            }
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else if ProcessInfo.processInfo.systemUptime - popoverLastClosedAt < 0.2 {
            // Avoid re-opening immediately if .transient just closed it on the same mouseDown
            return
        } else {
            openPopover()
        }
    }

    private func applyAppearance() {
        let appearance = Settings.shared.appearance.nsAppearance
        NSApp.appearance = appearance
        popover?.appearance = appearance
        popover?.contentViewController?.view.window?.appearance = appearance
        SettingsWindowController.shared.applyAppearance(appearance)
        MeetingReminderManager.shared.applyAppearance(appearance)
    }

    private func openPopover() {
        guard let button = statusItem.button else { return }
        // Show immediately using cached in-memory calendar data (0ms main-thread blocking!)
        let appearance = Settings.shared.appearance.nsAppearance
        popover.appearance = appearance
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.appearance = appearance
        popover.contentViewController?.view.window?.makeKey()
        installGlobalClickMonitor()

        // Refresh EventKit asynchronously in the background if stale (> 15s)
        CalendarStore.shared.reloadIfStale(maxAge: 15)
        // Throttled silent background check for newer GitHub Releases (60s cooldown)
        Updater.shared.checkIfDue(minInterval: 60)
    }

    private func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
        removeGlobalClickMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        popoverLastClosedAt = ProcessInfo.processInfo.systemUptime
        removeGlobalClickMonitor()
    }

    private func installGlobalClickMonitor() {
        removeGlobalClickMonitor()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                self?.closePopover()
            }
        }
    }

    private func removeGlobalClickMonitor() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
    }

    @objc private func refreshCalendars() {
        CalendarStore.shared.reloadAll()
        updateStatusItem()
    }

    @objc private func openCalendarApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    @objc private func openSettings() {
        closePopover()
        SettingsWindowController.shared.show()
    }

    @objc private func checkForUpdates() {
        closePopover()
        SettingsWindowController.shared.showGeneralTab()
        Updater.shared.checkNow()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
