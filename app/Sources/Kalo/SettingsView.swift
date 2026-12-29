import AppKit
import Combine
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case menuBar
    case calendar
    case holidays
    case reminders
    case meetingAccounts
    case worldClocks

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .menuBar: return "Menu Bar"
        case .calendar: return "Calendar"
        case .holidays: return "Holidays"
        case .reminders: return "Reminders"
        case .meetingAccounts: return "Integrations"
        case .worldClocks: return "World Clocks"
        case .general: return "General"
        }
    }

    var subtitleKey: String {
        switch self {
        case .menuBar: return "Customize what appears in the macOS menu bar."
        case .calendar: return "Choose calendars, week layout, and event filtering."
        case .holidays: return "Choose countries, popular festivals, and custom annual dates."
        case .reminders: return "Sync Apple Reminders lists, overdue tasks, and display preferences."
        case .meetingAccounts: return "Connect meeting platforms through macOS Calendar."
        case .worldClocks: return "Track live times across cities in the popover footer."
        case .general: return "Language, appearance, startup, and app diagnostics."
        }
    }

    var symbol: String {
        switch self {
        case .menuBar: return "clock.fill"
        case .calendar: return "calendar"
        case .holidays: return "flag.fill"
        case .reminders: return "checklist"
        case .meetingAccounts: return "video.fill"
        case .worldClocks: return "globe"
        case .general: return "gearshape.fill"
        }
    }

    /// Subtle accent badge color for the sidebar icon.
    var badgeColor: Color {
        switch self {
        case .menuBar: return Color(hex: 0x2F7CF6)
        case .calendar: return Color(hex: 0xE5484D)
        case .holidays: return Color(hex: 0xD9465F)
        case .reminders: return Color(hex: 0xF59E0B)
        case .meetingAccounts: return Color(hex: 0x6E56CF)
        case .worldClocks: return Color(hex: 0x2E9E6B)
        case .general: return Color(hex: 0x7A7F87)
        }
    }
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var store: CalendarStore
    @ObservedObject var reminderStore: ReminderStore
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var holidayStore = HolidayStore.shared
    @State private var selectedTab: SettingsTab
    @State private var hoveredTab: SettingsTab?
    @State private var previewDate: Date
    private let fixedNow: Date?
    @State private var timeZoneQuery: String = ""
    @State private var holidayRegionQuery: String = ""
    @State private var customHolidayName: String = ""
    @State private var customHolidayCalendar: CustomHoliday.CalendarKind = .solar
    @State private var customHolidayMonth: Int = 1
    @State private var customHolidayDay: Int = 1
    @State private var customHolidayIsOffDay: Bool = false
    @State private var selectedMeetingProvider: MeetingIntegrationProvider = .tencentMeeting

    private let previewTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(
        settings: Settings,
        store: CalendarStore,
        reminderStore: ReminderStore? = nil,
        initialTab: SettingsTab = .general,
        fixedNow: Date? = nil
    ) {
        self.settings = settings
        self.store = store
        self.reminderStore = reminderStore ?? .shared
        self.fixedNow = fixedNow
        _selectedTab = State(initialValue: initialTab)
        _previewDate = State(initialValue: fixedNow ?? Date())
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Design.hairline)
                .frame(width: 1)
            detailPane
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Design.settingsSurface)
        .ignoresSafeArea()
        .preferredColorScheme(settings.appearance.colorScheme)
        .onReceive(previewTimer) { tick in
            if fixedNow == nil {
                previewDate = tick
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kaloSelectGeneralSettingsTab)) { _ in
            selectedTab = .general
        }
        .onReceive(NotificationCenter.default.publisher(for: .kaloSelectRemindersSettingsTab)) { _ in
            selectedTab = .reminders
        }
    }

    // MARK: - Unified Translucent Sidebar

    private var sidebar: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.1"

        return ZStack(alignment: .topLeading) {
            SidebarMaterialView()
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 4) {
                ForEach(SettingsTab.allCases) { tab in
                    sidebarItem(tab)
                }

                Spacer()

                // Quiet version badge anchored at bottom of sidebar
                HStack(spacing: 8) {
                    if let icon = NSApp.applicationIconImage {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 22, height: 22)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Kalo")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.85))
                        Text("v\(version)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 14)
            }
            .padding(.top, Design.sidebarTopPadding)
            .padding(.horizontal, 10)
        }
        .frame(width: Design.sidebarWidth)
    }

    private func sidebarItem(_ tab: SettingsTab) -> some View {
        let isSelected = selectedTab == tab
        let isHovered = hoveredTab == tab

        return Button {
            selectedTab = tab
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(tab.badgeColor)
                    Image(systemName: tab.symbol)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 21, height: 21)

                Text(L.t(tab.titleKey))
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.82))

                Spacer()

                if tab == .general && updater.state.availableUpdate != nil {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 7, height: 7)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.primary.opacity(0.10)
                            : (isHovered ? Color.primary.opacity(0.05) : Color.clear)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .withoutFocusRing()
        .onHover { hovering in
            hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
        }
    }

    // MARK: - Detail Content Area

    private var detailPane: some View {
        GeometryReader { geometry in
            ScrollView {
                if selectedTab == .meetingAccounts {
                    meetingAccountsDetailPane(minHeight: geometry.size.height)
                } else {
                    standardDetailPane
                }
            }
            .scrollIndicators(.never)
        }
    }

    private var pageHeaderText: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(L.t(selectedTab.titleKey))
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.primary)
            Text(L.t(selectedTab.subtitleKey))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private var standardDetailPane: some View {
        VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            pageHeaderText
                .padding(.bottom, 2)

            switch selectedTab {
            case .menuBar:
                menuBarTab
            case .calendar:
                calendarTab
            case .holidays:
                holidaysTab
            case .reminders:
                remindersTab
            case .meetingAccounts:
                EmptyView()
            case .worldClocks:
                worldClocksTab
            case .general:
                generalTab
            }
        }
        .frame(maxWidth: Design.contentMaxWidth, alignment: .leading)
        .padding(.horizontal, Design.pagePadding)
        .padding(.top, 26)
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity, alignment: .top)
        .background(ScrollViewScrollerHider())
    }

    private func meetingAccountsDetailPane(minHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                pageHeaderText
                Spacer(minLength: 12)
                MeetingProviderPicker(selection: $selectedMeetingProvider)
            }
            .frame(maxWidth: Design.contentMaxWidth, alignment: .leading)
            .padding(.horizontal, Design.pagePadding)
            .padding(.top, 26)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(Design.settingsRowDivider)
                .frame(height: 1)

            MeetingAccountsSettingsView(store: store, provider: selectedMeetingProvider)
                .frame(maxWidth: Design.contentMaxWidth, alignment: .leading)
                .padding(.horizontal, Design.pagePadding)
                .padding(.top, 20)
                .padding(.bottom, 30)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Design.settingsCardFill)
        }
        .frame(minHeight: minHeight, alignment: .top)
        .background(ScrollViewScrollerHider())
    }

    // MARK: - Menu Bar Tab

    private var menuBarTab: some View {
        let nextSummary: NextEventMenuBarSummary? = store.upNextEvent.map {
            NextEventMenuBarSummary(title: $0.title, startDate: $0.startDate, endDate: $0.endDate)
        }
        let annotation = settings.showLunarInMenuBar
            ? CalendarAnnotations.summary(
                for: previewDate,
                calendar: settings.effectiveCalendar,
                options: settings.annotationOptions(holidaysByDate: holidayStore.holidaysByDate)
            )
            : nil
        let previewText = MenuBarFormatter.formatTitle(
            date: previewDate,
            config: settings.menuBarConfig,
            locale: settings.effectiveLocale,
            calendar: settings.effectiveCalendar,
            nextEvent: nextSummary,
            annotation: annotation
        )

        return VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            // Live macOS Menu Bar Preview Stage
            SettingsGroup(title: L.t("Preview")) {
                VStack(spacing: 12) {
                    ZStack {
                        // Subtle wallpaper-inspired gradient backdrop
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(hex: 0x1D2538),
                                        Color(hex: 0x2B3A55),
                                        Color(hex: 0x1F2A3C),
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(height: 58)

                        // Simulated macOS menu bar pill
                        HStack(spacing: 5) {
                            if let img = MenuBarFormatter.menuBarIcon(
                                style: settings.iconStyle,
                                date: previewDate,
                                calendar: settings.effectiveCalendar
                            ) {
                                Image(nsImage: img)
                                    .renderingMode(.template)
                                    .foregroundStyle(.white)
                            }
                            if !previewText.isEmpty {
                                Text(previewText)
                                    .font(
                                        settings.useMonospacedDigits
                                            ? .system(size: 13, weight: .medium).monospacedDigit()
                                            : .system(size: 13, weight: .medium)
                                    )
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial.opacity(0.45), in: RoundedRectangle(cornerRadius: 5.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5.5)
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75)
                        )
                    }

                    // Quick Preset Chips
                    HStack(spacing: 6) {
                        Text(L.t("Presets"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        presetChip(L.t("Time Only"), .timeOnly)
                        presetChip(L.t("Date & Time Preset"), .dateAndTime)
                        presetChip(L.t("Full with Seconds"), .fullWithSeconds)
                        presetChip(L.t("Week & Date"), .weekAndDate)
                    }
                }
                .padding(14)
            }

            // Icon & Date
            SettingsGroup(title: L.t("Date & Time")) {
                SettingRow(label: L.t("Icon")) {
                    PillSegmentedControl(
                        options: MenuBarIconStyle.allCases,
                        selection: $settings.iconStyle,
                        label: { L.t($0.titleKey) }
                    )
                }

                SettingsRowDivider()
                SettingRow(label: L.t("Show Date")) {
                    SettingSwitch(isOn: $settings.showDate)
                }

                if settings.showDate {
                    SettingsRowDivider()
                    SettingRow(label: L.t("Date Format")) {
                        Picker("", selection: $settings.dateFormatStyle) {
                            ForEach(MenuBarDateFormatStyle.allCases) { style in
                                Text(style.sample(for: previewDate, locale: settings.effectiveLocale))
                                    .tag(style)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }
                }

                SettingsRowDivider()
                SettingRow(label: L.t("Show Day of Week")) {
                    SettingSwitch(isOn: $settings.showWeekday)
                }

                if settings.showWeekday {
                    SettingsRowDivider()
                    SettingRow(label: L.t("Weekday Style")) {
                        PillSegmentedControl(
                            options: WeekdayStyle.allCases,
                            selection: $settings.weekdayStyle,
                            label: { L.t($0.titleKey) }
                        )
                    }
                }

                SettingsRowDivider()
                SettingRow(label: L.t("Show Week Number")) {
                    SettingSwitch(isOn: $settings.showWeekNumber)
                }

                SettingsRowDivider()
                SettingRow(label: L.t("Show Lunar Date")) {
                    SettingSwitch(isOn: $settings.showLunarInMenuBar)
                }

                SettingsRowDivider()
                SettingRow(label: L.t("Show Time")) {
                    SettingSwitch(isOn: $settings.showTime)
                }

                if settings.showTime {
                    SettingsRowDivider()
                    SettingRow(label: L.t("24-Hour Clock")) {
                        SettingSwitch(isOn: $settings.use24HourClock)
                    }

                    if !settings.use24HourClock {
                        SettingsRowDivider()
                        SettingRow(label: L.t("Show AM/PM")) {
                            SettingSwitch(isOn: $settings.showAMPM)
                        }
                    }

                    SettingsRowDivider()
                    SettingRow(label: L.t("Show Seconds")) {
                        SettingSwitch(isOn: $settings.showSeconds)
                    }

                    SettingsRowDivider()
                    SettingRow(
                        label: L.t("Use Monospaced Digits"),
                        description: L.t("Prevents menu bar items from shifting when seconds tick.")
                    ) {
                        SettingSwitch(isOn: $settings.useMonospacedDigits)
                    }
                }
            }

            // Upcoming Event in Menu Bar
            SettingsGroup(
                title: L.t("Upcoming Event in Menu Bar"),
                footer: L.t("Only show events starting within 2 hours")
            ) {
                SettingRow(label: L.t("Show Next Event")) {
                    SettingSwitch(isOn: $settings.showNextEventInMenuBar)
                }

                if settings.showNextEventInMenuBar {
                    SettingsRowDivider()
                    SettingRow(label: L.t("Max Title Length")) {
                        HStack(spacing: 8) {
                            Text("\(settings.nextEventMaxLength)")
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 24, alignment: .trailing)
                            Stepper("", value: $settings.nextEventMaxLength, in: 10...40, step: 2)
                                .labelsHidden()
                                .controlSize(.small)
                        }
                    }
                }
            }

            // Custom Date Format
            SettingsGroup(
                title: L.t("Custom Format"),
                footer: L.t("Leave empty to use the switches above.")
            ) {
                SettingRow(label: L.t("Format String")) {
                    TextField(L.t("Example: EEE MMM d HH:mm:ss"), text: $settings.customFormat)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 230)
                }
            }
        }
    }

    private func presetChip(_ title: String, _ preset: MenuBarPreset) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                settings.applyPreset(preset)
            }
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.85))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Design.settingsControlFill)
                )
        }
        .buttonStyle(.plain)
        .withoutFocusRing()
    }

    // MARK: - Calendar Tab

    private var calendarTab: some View {
        let grouped = groupedCalendars()

        return VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            // Permission Status
            SettingsGroup(title: L.t("Calendar Access")) {
                SettingRow(
                    label: L.t("System Calendar Permission"),
                    description: store.authState == .authorized
                        ? L.t("Connected to macOS Calendar and synced accounts.")
                        : L.t("Grant access so Kalo can show your daily events and one-click meeting join buttons.")
                ) {
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(store.authState == .authorized ? Color.green : Color.orange)
                                .frame(width: 7, height: 7)
                            Text(L.t(store.authState.titleKey))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Design.settingsControlFill, in: Capsule())

                        if store.authState == .notDetermined {
                            Button(L.t("Grant Calendar Access")) {
                                store.requestAccess()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        } else if store.authState != .authorized {
                            Button(L.t("Open System Settings")) {
                                store.openCalendarPrivacySettings()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }

                        Button {
                            store.reloadAll()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11.5))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help(L.t("Refresh Calendars"))
                    }
                }
            }

            // Meeting Reminders
            SettingsGroup(
                title: L.t("Meeting Reminders"),
                footer: L.t("Floating cards appear above your current window with a live countdown and one-click Join button.")
            ) {
                SettingRow(
                    label: L.t("Enable Meeting Reminders"),
                    description: L.t("Alert before upcoming meetings start.")
                ) {
                    SettingSwitch(isOn: $settings.remindersEnabled)
                }

                if settings.remindersEnabled {
                    SettingsRowDivider()
                    SettingRow(label: L.t("Reminder Style")) {
                        PillSegmentedControl(
                            options: ReminderStyle.allCases,
                            selection: $settings.reminderStyle,
                            label: { L.t($0.titleKey) }
                        )
                        .onChange(of: settings.reminderStyle) { _, newStyle in
                            if newStyle != .floatingCard {
                                MeetingReminderManager.shared.requestNotificationPermissionIfNeeded()
                            }
                        }
                    }

                    SettingsRowDivider()
                    SettingRow(label: L.t("Remind Before")) {
                        PillSegmentedControl(
                            options: ReminderLeadMinutes.allCases,
                            selection: $settings.reminderLeadMinutes,
                            label: { L.f("%d min", $0.rawValue) }
                        )
                    }

                    SettingsRowDivider()
                    SettingRow(
                        label: L.t("Only Events with Meeting Link"),
                        description: L.t("Skip non-meeting blocks like lunch or focus time.")
                    ) {
                        SettingSwitch(isOn: $settings.remindOnlyWithMeetingLink)
                    }

                    SettingsRowDivider()
                    SettingRow(label: L.t("Play Alert Sound")) {
                        SettingSwitch(isOn: $settings.reminderSoundEnabled)
                    }

                    SettingsRowDivider()
                    SettingRow(
                        label: L.t("Test Reminder"),
                        description: L.t("Preview how the meeting alert looks right now.")
                    ) {
                        Button(L.t("Preview Reminder")) {
                            MeetingReminderManager.shared.sendPreviewReminder()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            // Popover Sections
            SettingsGroup(title: L.t("Popover Sections")) {
                SettingRow(
                    label: L.t("Show Events in Popover"),
                    description: L.t("Displays the selected day's events below the calendar.")
                ) {
                    SettingSwitch(isOn: $settings.showEventsInPopover)
                }

                if settings.showEventsInPopover {
                    SettingsRowDivider()
                    SettingRow(label: L.t("Event List Style")) {
                        PillSegmentedControl(
                            options: EventListStyle.allCases,
                            selection: $settings.eventListStyle,
                            label: { L.t($0.titleKey) }
                        )
                    }
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Show World Clocks in Popover"),
                    description: L.t("Displays a compact city clock strip at the bottom of the popover.")
                ) {
                    SettingSwitch(isOn: $settings.showWorldClocks)
                }
            }

            // Display Preferences
            SettingsGroup(title: L.t("Calendar Display")) {
                SettingRow(label: L.t("First Day of Week")) {
                    PillSegmentedControl(
                        options: FirstDayOfWeekOption.allCases,
                        selection: $settings.firstDayOfWeek,
                        label: { L.t($0.titleKey) }
                    )
                }

                SettingsRowDivider()
                SettingRow(label: L.t("Show Week Numbers in Calendar")) {
                    SettingSwitch(isOn: $settings.showCalendarWeekNumbers)
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Holiday Regions"),
                    description: settings.holidayRegions.isEmpty
                        ? L.t("No regions")
                        : L.f("%d regions enabled", settings.holidayRegions.count)
                ) {
                    HStack(spacing: 8) {
                        if !settings.holidayRegions.isEmpty {
                            Text(settings.holidayRegions.prefix(5).map(\.flag).joined(separator: " "))
                                .font(.system(size: 13))
                        }
                        Button(L.t("Manage…")) {
                            selectedTab = .holidays
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Show Lunar Calendar"),
                    description: L.t("Lunar dates and zodiac labels.")
                ) {
                    SettingSwitch(isOn: $settings.showLunarCalendar)
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Show Solar Terms"),
                    description: L.t("Chinese 24 solar terms.")
                ) {
                    SettingSwitch(isOn: $settings.showSolarTerms)
                }

                SettingsRowDivider()
                SettingRow(label: L.t("Show All-Day Events")) {
                    SettingSwitch(isOn: $settings.showAllDayEvents)
                        .onChange(of: settings.showAllDayEvents) { _, _ in store.reloadAll() }
                }

                SettingsRowDivider()
                SettingRow(label: L.t("Show Declined Events")) {
                    SettingSwitch(isOn: $settings.showDeclinedEvents)
                        .onChange(of: settings.showDeclinedEvents) { _, _ in store.reloadAll() }
                }
            }

            // Calendars Selection Grouped by Source
            SettingsGroup(title: L.t("Calendars")) {
                if store.calendars.isEmpty {
                    SettingRow(label: L.t("No calendars found")) {
                        EmptyView()
                    }
                } else {
                    HStack {
                        Text(L.f("%d of %d enabled", enabledCalendarCount, store.calendars.count))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(L.t("Select All")) {
                            settings.disabledCalendarIDs.removeAll()
                            store.reloadAll()
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 11.5))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)

                    ForEach(Array(grouped.enumerated()), id: \.element.source) { groupIndex, group in
                        if groupIndex > 0 || !store.calendars.isEmpty {
                            SettingsRowDivider(inset: 0)
                        }
                        Text(group.source)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .textCase(.uppercase)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.top, 9)
                            .padding(.bottom, 4)

                        ForEach(Array(group.calendars.enumerated()), id: \.element.id) { idx, cal in
                            if idx > 0 {
                                SettingsRowDivider(inset: 34)
                            }
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(Color(nsColor: cal.color))
                                    .frame(width: 9, height: 9)
                                Text(cal.title)
                                    .font(.system(size: 13))
                                Spacer()
                                SettingSwitch(isOn: Binding(
                                    get: { settings.isCalendarEnabled(cal.id) },
                                    set: { enabled in
                                        settings.setCalendarEnabled(cal.id, enabled: enabled)
                                        store.reloadAll()
                                    }
                                ))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8.5)
                        }
                    }
                }
            }

            // Sample Events Toggle
            SettingsGroup(title: L.t("Demo Mode")) {
                SettingRow(
                    label: L.t("Sample Events"),
                    description: L.t("Use Sample Events (for testing without calendar data)")
                ) {
                    SettingSwitch(isOn: $settings.useSampleEvents)
                        .onChange(of: settings.useSampleEvents) { _, _ in
                            store.reloadAll()
                            reminderStore.reloadAll()
                        }
                }
            }
        }
    }

    // MARK: - Reminders Tab

    private var remindersTab: some View {
        let grouped = groupedReminderLists()

        return VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            // Permission & Master Toggle
            SettingsGroup(title: L.t("Reminders Access")) {
                SettingRow(
                    label: L.t("Show Reminders in Popover"),
                    description: L.t("Display due tasks alongside calendar events and check them off inline.")
                ) {
                    SettingSwitch(isOn: $settings.showRemindersInPopover)
                        .onChange(of: settings.showRemindersInPopover) { _, enabled in
                            if enabled {
                                if reminderStore.authState == .notDetermined && !settings.useSampleEvents {
                                    reminderStore.requestAccess()
                                } else {
                                    reminderStore.reloadAll()
                                }
                            }
                        }
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("System Reminders Permission"),
                    description: reminderStore.authState == .authorized
                        ? L.t("Connected to Apple Reminders and synced lists.")
                        : L.t("Grant access so Kalo can show due tasks, overdue reminders, and inline check-off.")
                ) {
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(reminderStore.authState == .authorized ? Color.green : Color.orange)
                                .frame(width: 7, height: 7)
                            Text(L.t(reminderStore.authState.titleKey))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Design.settingsControlFill, in: Capsule())

                        if reminderStore.authState == .notDetermined {
                            Button(L.t("Grant Reminders Access")) {
                                reminderStore.requestAccess()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        } else if reminderStore.authState != .authorized {
                            Button(L.t("Open System Settings")) {
                                reminderStore.openRemindersPrivacySettings()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }

                        Button {
                            reminderStore.reloadAll()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11.5))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help(L.t("Refresh Reminders"))
                    }
                }
            }

            // Display Preferences
            SettingsGroup(title: L.t("Reminders Display")) {
                SettingRow(label: L.t("Display Layout")) {
                    PillSegmentedControl(
                        options: RemindersDisplayLayout.allCases,
                        selection: $settings.remindersLayout,
                        label: { L.t($0.titleKey) }
                    )
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Show Overdue on Today"),
                    description: L.t("Surface incomplete reminders from previous days at the top of Today.")
                ) {
                    SettingSwitch(isOn: $settings.showOverdueRemindersOnToday)
                }

                SettingsRowDivider()
                SettingRow(label: L.t("Show Completed Reminders")) {
                    SettingSwitch(isOn: $settings.showCompletedReminders)
                        .onChange(of: settings.showCompletedReminders) { _, _ in
                            reminderStore.reloadAll()
                        }
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Show Undated Reminders"),
                    description: L.t("Display reminders without a due date in a collapsible inbox section.")
                ) {
                    SettingSwitch(isOn: $settings.showUndatedReminders)
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Show Indicators on Calendar"),
                    description: L.t("Show hollow rings on calendar days that have incomplete reminders.")
                ) {
                    SettingSwitch(isOn: $settings.showReminderIndicatorsInCalendar)
                }
            }

            // Reminder Lists Selection Grouped by Source
            SettingsGroup(title: L.t("Reminder Lists")) {
                if reminderStore.lists.isEmpty {
                    SettingRow(label: L.t("No reminder lists found")) {
                        EmptyView()
                    }
                } else {
                    HStack {
                        Text(L.f("%d of %d lists enabled", enabledReminderListCount, reminderStore.lists.count))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(L.t("Select All")) {
                            settings.disabledReminderListIDs.removeAll()
                            reminderStore.reloadAll()
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 11.5))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)

                    ForEach(Array(grouped.enumerated()), id: \.element.source) { groupIndex, group in
                        if groupIndex > 0 || !reminderStore.lists.isEmpty {
                            SettingsRowDivider(inset: 0)
                        }
                        Text(group.source)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .textCase(.uppercase)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.top, 9)
                            .padding(.bottom, 4)

                        ForEach(Array(group.lists.enumerated()), id: \.element.id) { idx, list in
                            if idx > 0 {
                                SettingsRowDivider(inset: 34)
                            }
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(Color(nsColor: list.color))
                                    .frame(width: 9, height: 9)
                                Text(list.title)
                                    .font(.system(size: 13))
                                Spacer()
                                SettingSwitch(isOn: Binding(
                                    get: { settings.isReminderListEnabled(list.id) },
                                    set: { enabled in
                                        settings.setReminderListEnabled(list.id, enabled: enabled)
                                        reminderStore.reloadAll()
                                    }
                                ))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8.5)
                        }
                    }
                }
            }
        }
    }

    private var enabledReminderListCount: Int {
        reminderStore.lists.filter { settings.isReminderListEnabled($0.id) }.count
    }

    private func groupedReminderLists() -> [(source: String, lists: [ReminderListInfo])] {
        var order: [String] = []
        var map: [String: [ReminderListInfo]] = [:]
        for list in reminderStore.lists {
            let key = list.sourceTitle.isEmpty ? L.t("Reminders") : list.sourceTitle
            if map[key] == nil { order.append(key) }
            map[key, default: []].append(list)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    private var enabledCalendarCount: Int {
        store.calendars.filter { settings.isCalendarEnabled($0.id) }.count
    }

    private func groupedCalendars() -> [(source: String, calendars: [CalendarSourceInfo])] {
        var order: [String] = []
        var map: [String: [CalendarSourceInfo]] = [:]
        for cal in store.calendars {
            let key = cal.sourceTitle.isEmpty ? L.t("Calendar") : cal.sourceTitle
            if map[key] == nil { order.append(key) }
            map[key, default: []].append(cal)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    // MARK: - Holidays Tab

    private var holidaysTab: some View {
        let filteredRegions = matchingHolidayRegions(query: holidayRegionQuery)
        let suggested = suggestedRegionsFromWorldClocks

        return VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            SettingsGroup(
                title: L.t("Enabled Regions"),
                footer: L.t("First region controls off-day badges and takes priority when holidays overlap. Mainland China adjusted workdays sync automatically.")
            ) {
                if settings.holidayRegions.isEmpty {
                    SettingRow(
                        label: L.t("No holiday regions enabled"),
                        description: L.t("Add countries below to display public holidays and popular festivals on the calendar.")
                    ) {
                        EmptyView()
                    }
                } else {
                    ForEach(Array(settings.holidayRegions.enumerated()), id: \.element.id) { idx, region in
                        if idx > 0 {
                            SettingsRowDivider()
                        }
                        HStack(spacing: 10) {
                            regionFlagBadge(region, fontSize: 16)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(L.t(region.nameKey))
                                        .font(.system(size: 13, weight: .medium))
                                    if idx == 0 {
                                        Text(L.t("Primary"))
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(Design.festivalRed)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(Design.festivalRed.opacity(0.12), in: Capsule())
                                    }
                                }
                                Text(L.t(region.summaryKey))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 6)
                            if settings.holidayRegions.count > 1 {
                                HStack(spacing: 3) {
                                    Button {
                                        settings.moveHolidayRegion(at: idx, by: -1)
                                    } label: {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 10, weight: .semibold))
                                            .frame(width: 20, height: 20)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                    .disabled(idx == 0)
                                    .help(L.t("Move Up"))

                                    Button {
                                        settings.moveHolidayRegion(at: idx, by: 1)
                                    } label: {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 10, weight: .semibold))
                                            .frame(width: 20, height: 20)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                    .disabled(idx == settings.holidayRegions.count - 1)
                                    .help(L.t("Move Down"))
                                }
                            }
                            Button {
                                settings.holidayRegions.removeAll { $0 == region }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.secondary.opacity(0.8))
                            }
                            .buttonStyle(.plain)
                            .withoutFocusRing()
                            .help(L.t("Remove"))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9.5)
                    }
                }
            }

            SettingsGroup(title: L.t("Add Country or Region")) {
                if !suggested.isEmpty && holidayRegionQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(L.t("Suggested from World Clocks"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .textCase(.uppercase)
                        HStack(spacing: 6) {
                            ForEach(suggested) { region in
                                Button {
                                    if !settings.holidayRegions.contains(region) {
                                        settings.holidayRegions.append(region)
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        regionFlagBadge(region, fontSize: 11.5)
                                        Text(L.t(region.nameKey))
                                            .font(.system(size: 11.5, weight: .medium))
                                        Image(systemName: "plus")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .withoutFocusRing()
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9.5)
                    SettingsRowDivider()
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    TextField(L.t("Search country or region…"), text: $holidayRegionQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                    if !holidayRegionQuery.isEmpty {
                        Button {
                            holidayRegionQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                ForEach(Array(filteredRegions.prefix(10).enumerated()), id: \.element.id) { _, region in
                    SettingsRowDivider()
                    let alreadyAdded = settings.holidayRegions.contains(region)
                    HStack(spacing: 10) {
                        regionFlagBadge(region, fontSize: 15)
                        VStack(alignment: .leading, spacing: 1.5) {
                            HStack(spacing: 5) {
                                Text(L.t(region.nameKey))
                                    .font(.system(size: 12.5, weight: .medium))
                                Text(region.code)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                            }
                            Text(L.t(region.summaryKey))
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Button {
                            if !alreadyAdded {
                                settings.holidayRegions.append(region)
                            }
                        } label: {
                            Image(systemName: alreadyAdded ? "checkmark" : "plus")
                                .font(.system(size: 10.5, weight: .semibold))
                                .frame(width: 22, height: 20)
                        }
                        .disabled(alreadyAdded)
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7.5)
                }
            }

            SettingsGroup(title: L.t("Holiday Display")) {
                SettingRow(
                    label: L.t("Holiday Names"),
                    description: L.t("Show each country's traditional holidays in its native language, independent of app language.")
                ) {
                    PillSegmentedControl(
                        options: HolidayNameStyle.allCases,
                        selection: $settings.holidayNameStyle,
                        label: { L.t($0.titleKey) }
                    )
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Show Popular Cultural Festivals"),
                    description: L.t("Include well-known non-statutory festivals like Valentine's Day, Halloween, and Lantern Festival.")
                ) {
                    SettingSwitch(isOn: $settings.showTraditionalFestivals)
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Show Lunar Calendar"),
                    description: L.t("Lunar dates and zodiac labels.")
                ) {
                    SettingSwitch(isOn: $settings.showLunarCalendar)
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Show Solar Terms"),
                    description: L.t("Chinese 24 solar terms.")
                ) {
                    SettingSwitch(isOn: $settings.showSolarTerms)
                }
            }

            SettingsGroup(title: L.t("Custom Holidays")) {
                if settings.customHolidays.isEmpty {
                    SettingRow(label: L.t("No custom holidays yet")) {
                        EmptyView()
                    }
                } else {
                    ForEach(Array(settings.customHolidays.enumerated()), id: \.element.id) { idx, item in
                        if idx > 0 {
                            SettingsRowDivider()
                        }
                        HStack(spacing: 10) {
                            Text("★")
                                .font(.system(size: 12))
                                .foregroundStyle(Design.secondaryHolidayTint)
                            VStack(alignment: .leading, spacing: 1.5) {
                                HStack(spacing: 6) {
                                    Text(item.name)
                                        .font(.system(size: 13, weight: .medium))
                                    if item.isOffDay {
                                        Text(L.t("Off"))
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(Design.festivalRed)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Design.festivalRed.opacity(0.12), in: Capsule())
                                    }
                                }
                                Text("\(L.t(item.calendarKind.titleKey)) · \(item.formattedDate)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                settings.customHolidays.removeAll { $0.id == item.id }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.secondary.opacity(0.8))
                            }
                            .buttonStyle(.plain)
                            .withoutFocusRing()
                            .help(L.t("Remove"))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8.5)
                    }
                }

                SettingsRowDivider()
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        TextField(L.t("Holiday name…"), text: $customHolidayName)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))

                        Picker("", selection: $customHolidayCalendar) {
                            ForEach(CustomHoliday.CalendarKind.allCases) { kind in
                                Text(L.t(kind.titleKey)).tag(kind)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 92)

                        Picker("", selection: $customHolidayMonth) {
                            ForEach(1...12, id: \.self) { m in
                                Text(String(format: "%02d", m)).tag(m)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 56)

                        Picker("", selection: $customHolidayDay) {
                            ForEach(1...(customHolidayCalendar == .lunar ? 30 : 31), id: \.self) { d in
                                Text(String(format: "%02d", d)).tag(d)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 56)
                    }

                    HStack {
                        Toggle(L.t("Mark as off-day"), isOn: $customHolidayIsOffDay)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(L.t("Add")) {
                            let trimmed = customHolidayName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            let maxDay = customHolidayCalendar == .lunar ? 30 : 31
                            settings.customHolidays.append(CustomHoliday(
                                name: trimmed,
                                month: customHolidayMonth,
                                day: min(customHolidayDay, maxDay),
                                calendarKind: customHolidayCalendar,
                                isOffDay: customHolidayIsOffDay
                            ))
                            customHolidayName = ""
                            customHolidayIsOffDay = false
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(customHolidayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        }
    }

    @ViewBuilder
    private func regionFlagBadge(_ region: HolidayRegion, fontSize: CGFloat) -> some View {
        if let emoji = region.flagEmoji {
            Text(emoji)
                .font(.system(size: fontSize))
                .frame(minWidth: fontSize + 3, alignment: .center)
        } else {
            Text(region.code)
                .font(.system(size: max(8.5, fontSize * 0.6), weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 3.5)
                .padding(.vertical, 1.5)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                .frame(minWidth: fontSize + 3, alignment: .center)
        }
    }

    private var suggestedRegionsFromWorldClocks: [HolidayRegion] {
        var result: [HolidayRegion] = []
        for clock in settings.worldClocks {
            if let region = HolidayRegion.fromTimeZoneIdentifier(clock.timeZoneIdentifier),
               !settings.holidayRegions.contains(region),
               !result.contains(region)
            {
                result.append(region)
            }
        }
        return Array(result.prefix(4))
    }

    private func matchingHolidayRegions(query: String) -> [HolidayRegion] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty {
            return HolidayRegion.allCases
        }
        return HolidayRegion.allCases.filter { region in
            region.code.lowercased().contains(q)
                || region.nameKey.lowercased().contains(q)
                || L.t(region.nameKey).lowercased().contains(q)
                || region.summaryKey.lowercased().contains(q)
                || L.t(region.summaryKey).lowercased().contains(q)
        }
    }

    // MARK: - World Clocks Tab

    private var worldClocksTab: some View {
        let filteredIDs = matchingTimeZones(query: timeZoneQuery)

        return VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            SettingsGroup(title: L.t("Configured Time Zones")) {
                if settings.worldClocks.isEmpty {
                    SettingRow(label: L.t("No world clocks configured")) {
                        EmptyView()
                    }
                } else {
                    ForEach(Array(settings.worldClocks.enumerated()), id: \.element.id) { idx, clock in
                        if idx > 0 {
                            SettingsRowDivider()
                        }
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(clock.displayName)
                                    .font(.system(size: 13, weight: .medium))
                                Text(clock.timeZoneIdentifier)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(formattedClockTime(clock.timeZone))
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Button {
                                settings.worldClocks.removeAll { $0.id == clock.id }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.secondary.opacity(0.8))
                            }
                            .buttonStyle(.plain)
                            .withoutFocusRing()
                            .help(L.t("Remove"))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9.5)
                    }
                }
            }

            SettingsGroup(title: L.t("Add Time Zone")) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    TextField(L.t("Search city or time zone…"), text: $timeZoneQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                    if !timeZoneQuery.isEmpty {
                        Button {
                            timeZoneQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                ForEach(Array(filteredIDs.prefix(10).enumerated()), id: \.element) { _, id in
                    SettingsRowDivider()
                    let alreadyAdded = settings.worldClocks.contains { $0.timeZoneIdentifier == id }
                    HStack {
                        Text(id.replacingOccurrences(of: "_", with: " "))
                            .font(.system(size: 12.5))
                        Spacer()
                        if let tz = TimeZone(identifier: id) {
                            Text(formattedClockTime(tz))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Button {
                            if !alreadyAdded {
                                let city = id.split(separator: "/").last
                                    .map { $0.replacingOccurrences(of: "_", with: " ") } ?? id
                                settings.worldClocks.append(WorldClockItem(timeZoneIdentifier: id, customName: city))
                            }
                        } label: {
                            Image(systemName: alreadyAdded ? "checkmark" : "plus")
                                .font(.system(size: 10.5, weight: .semibold))
                                .frame(width: 22, height: 20)
                        }
                        .disabled(alreadyAdded)
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7.5)
                }
            }
        }
    }

    // MARK: - General Tab

    private var generalTab: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.1"

        return VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            SettingsGroup(title: L.t("Startup & Appearance")) {
                SettingRow(
                    label: L.t("Launch at Login"),
                    description: L.t("Automatically start in the menu bar when you sign in.")
                ) {
                    SettingSwitch(isOn: Binding(
                        get: { settings.launchAtLogin },
                        set: { settings.setLaunchAtLogin($0) }
                    ))
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Appearance"),
                    description: L.t("Applies to both the calendar popover and settings.")
                ) {
                    AppearanceSelector(selection: $settings.appearance)
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Popover Style"),
                    description: L.t("Choose the visual style of the calendar popover.")
                ) {
                    PopoverStyleSelector(selection: $settings.popoverStyle)
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Language"),
                    description: L.t("Updates interface text and date formatting immediately.")
                ) {
                    Picker("", selection: $settings.uiLanguage) {
                        ForEach(L.languages, id: \.id) { lang in
                            Text(lang.name).tag(lang.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 136)
                }
            }

            SettingsGroup(title: L.t("Diagnostics")) {
                SettingRow(
                    label: L.t("Log File"),
                    description: Log.logFileURL.path
                ) {
                    Button(L.t("Show in Finder")) {
                        let url = Log.logFileURL
                        if !FileManager.default.fileExists(atPath: url.path) {
                            Log.info("Opened log file from Settings")
                        }
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            SettingsGroup(title: L.t("About")) {
                HStack(spacing: 14) {
                    if let icon = NSApp.applicationIconImage {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text("Kalo")
                                .font(.system(size: 14.5, weight: .semibold))
                            Text(L.f("Version %@", version))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Design.settingsControlFill, in: Capsule())
                        }
                        Text(L.t("A lightweight macOS menu bar clock, calendar, and one-click meeting launcher."))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Link(destination: URL(string: "https://github.com/godruoyi/Kalo")!) {
                            Label("github.com/godruoyi/Kalo", systemImage: "arrow.up.right.square")
                                .font(.system(size: 11))
                        }
                        .padding(.top, 2)
                    }
                    Spacer()
                }
                .padding(14)

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Automatically Check for Updates"),
                    description: L.t("Silently check GitHub Releases in the background.")
                ) {
                    SettingSwitch(isOn: $settings.autoCheckUpdates)
                }

                SettingsRowDivider()
                SettingRow(
                    label: L.t("Software Update"),
                    description: updateStatusDescription
                ) {
                    updateActionControl
                }
            }
        }
    }

    private var updateStatusDescription: String {
        switch updater.state {
        case .idle:
            return L.t("Signed & notarized releases from GitHub.")
        case .checking:
            return L.t("Checking for updates…")
        case .upToDate:
            return L.t("Kalo is up to date.")
        case .available(let info):
            if let err = updater.installError {
                return err
            }
            return L.f("Version %@ is ready to install.", info.version)
        case .downloading(let info, let progress):
            return L.f("Downloading v%@ (%d%%)…", info.version, Int(progress * 100))
        case .verifying(let info):
            return L.f("Verifying signature for v%@…", info.version)
        case .installing(let info):
            return L.f("Installing v%@ and relaunching…", info.version)
        case .error(let message):
            return message
        }
    }

    @ViewBuilder
    private var updateActionControl: some View {
        switch updater.state {
        case .idle, .upToDate, .error:
            Button(L.t("Check for Updates")) {
                updater.checkNow(openWindowIfAvailable: true)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

        case .checking:
            ProgressView()
                .controlSize(.small)

        case .available(let info):
            HStack(spacing: 8) {
                Button(L.t("View Update…")) {
                    UpdateWindowController.shared.show(info)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

        case .downloading(_, let progress):
            ProgressView(value: progress)
                .progressViewStyle(.linear)
                .frame(width: 96)

        case .verifying, .installing:
            ProgressView()
                .controlSize(.small)
        }
    }

    // MARK: - Helpers

    private func matchingTimeZones(query: String) -> [String] {
        let popular = [
            "America/Los_Angeles",
            "America/New_York",
            "Europe/London",
            "Europe/Berlin",
            "Asia/Tokyo",
            "Asia/Shanghai",
            "Asia/Singapore",
            "Australia/Sydney",
            "UTC",
        ]
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return popular }
        return TimeZone.knownTimeZoneIdentifiers.filter {
            $0.lowercased().replacingOccurrences(of: "_", with: " ").contains(q)
        }
    }

    private func formattedClockTime(_ tz: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = settings.effectiveLocale
        f.timeZone = tz
        f.dateFormat = settings.use24HourClock ? "HH:mm" : "h:mm a"
        return f.string(from: previewDate)
    }
}
