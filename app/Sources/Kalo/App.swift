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

        if let idx = args.firstIndex(of: "--style-comparison"), idx + 1 < args.count {
            let dir = args[idx + 1]
            let ok = MainActor.assumeIsolated {
                ScreenshotGenerator.generateStyleComparison(into: dir)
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
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: PopoverPanelController!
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
        ReminderStore.shared.reloadAll()
        if Settings.shared.holidayRegions.contains(.cn) {
            HolidayStore.shared.refreshIfNeeded(calendar: Settings.shared.effectiveCalendar)
        }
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
        ReminderStore.shared.flushPendingCompletions()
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
        let controller = PopoverPanelController {
            PopoverView(
                settings: Settings.shared,
                store: CalendarStore.shared,
                reminderStore: ReminderStore.shared,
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
        }
        controller.onRequestClose = { [weak self] in
            self?.closePopover()
        }
        popover = controller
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

        let openRemItem = NSMenuItem(title: L.t("Open Reminders App"), action: #selector(openRemindersApp), keyEquivalent: "")
        openRemItem.target = self
        contextMenu.addItem(openRemItem)

        contextMenu.addItem(NSMenuItem.separator())

        let settingsItem = NSMenuItem(title: L.t("Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        contextMenu.addItem(settingsItem)

        let updateItem: NSMenuItem
        if let info = Updater.shared.state.availableUpdate {
            updateItem = NSMenuItem(
                title: L.f("Update to v%@…", info.version),
                action: #selector(openUpdateWindow),
                keyEquivalent: ""
            )
        } else {
            updateItem = NSMenuItem(
                title: L.t("Check for Updates…"),
                action: #selector(checkForUpdates),
                keyEquivalent: ""
            )
        }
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

        Settings.shared.$holidayRegions
            .receive(on: RunLoop.main)
            .sink { regions in
                if regions.contains(.cn) {
                    HolidayStore.shared.refreshIfNeeded(calendar: Settings.shared.effectiveCalendar)
                }
            }
            .store(in: &cancellables)

        HolidayStore.shared.$holidaysByDate
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusItem()
            }
            .store(in: &cancellables)

        Updater.shared.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rebuildContextMenu()
            }
            .store(in: &cancellables)

        // Dismiss when another app becomes active (clicking outside the panel, the desktop, or another app's menu bar).
        NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.closePopover()
            }
        }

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
            // Use the native status item menu placement so the menu hangs directly under the
            // menu bar item, including when the menu bar is shown as a full-screen overlay.
            statusItem.popUpMenu(contextMenu)
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        let action = PopoverTogglePolicy.action(
            isShown: popover.isShown,
            secondsSinceClose: ProcessInfo.processInfo.systemUptime - popoverLastClosedAt
        )
        switch action {
        case .close:
            closePopover()
        case .ignore:
            break
        case .open:
            openPopover()
        }
    }

    private func applyAppearance() {
        let appearance = Settings.shared.appearance.nsAppearance
        NSApp.appearance = appearance
        popover?.applyAppearance(appearance)
        SettingsWindowController.shared.applyAppearance(appearance)
        UpdateWindowController.shared.applyAppearance(appearance)
        UpdateWindowController.shared.refreshTitle()
        MeetingReminderManager.shared.applyAppearance(appearance)
    }

    private func openPopover() {
        guard let button = statusItem.button else { return }
        // Show immediately using cached in-memory calendar data (0ms main-thread blocking!)
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button, appearance: Settings.shared.appearance.nsAppearance)
        installGlobalClickMonitor()

        // Refresh EventKit asynchronously in the background if stale (> 15s)
        CalendarStore.shared.reloadIfStale(maxAge: 15)
        ReminderStore.shared.reloadIfStale(maxAge: 15)
        // Throttled silent background check for newer GitHub Releases (60s cooldown)
        Updater.shared.checkIfDue(minInterval: 60)
    }

    private func closePopover() {
        ReminderStore.shared.flushPendingCompletions()
        let wasShown = popover.isShown
        popover.hide()
        if wasShown {
            popoverLastClosedAt = ProcessInfo.processInfo.systemUptime
        }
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
        ReminderStore.shared.reloadAll()
        updateStatusItem()
    }

    @objc private func openCalendarApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    @objc private func openRemindersApp() {
        ReminderStore.shared.openRemindersApp()
    }

    @objc private func openSettings() {
        closePopover()
        SettingsWindowController.shared.show()
    }

    @objc private func openUpdateWindow() {
        closePopover()
        if let info = Updater.shared.state.availableUpdate {
            UpdateWindowController.shared.show(info)
        }
    }

    @objc private func checkForUpdates() {
        closePopover()
        if let info = Updater.shared.state.availableUpdate {
            UpdateWindowController.shared.show(info)
            return
        }
        SettingsWindowController.shared.showGeneralTab()
        Updater.shared.checkNow(openWindowIfAvailable: true)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
