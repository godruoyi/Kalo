import AppKit
import Combine
import SwiftUI

/// "Soft" popover style: the same content and behavior as the classic popover, re-skinned with
/// neumorphic recessed panels and raised controls.
struct SoftPopoverView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var store: CalendarStore
    @ObservedObject var reminderStore: ReminderStore
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var holidayStore = HolidayStore.shared
    let onOpenSettings: () -> Void
    let onClosePopover: () -> Void
    let onQuit: () -> Void
    var fixedNow: Date? = nil

    @Environment(\.colorScheme) private var colorScheme

    private enum CalendarScope {
        case week
        case month
    }

    @State private var calendarScope: CalendarScope = .month
    @State private var expandedEventID: String?
    @State private var expandedReminderID: String?
    @State private var copiedEventID: String?
    @State private var isRemindersCollapsed: Bool = false
    @State private var isUndatedCollapsed: Bool = true
    @State private var now: Date

    private let clockTimer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    @MainActor
    init(
        settings: Settings,
        store: CalendarStore,
        reminderStore: ReminderStore? = nil,
        onOpenSettings: @escaping () -> Void,
        onClosePopover: @escaping () -> Void,
        onQuit: @escaping () -> Void,
        fixedNow: Date? = nil
    ) {
        self.settings = settings
        self.store = store
        self.reminderStore = reminderStore ?? .shared
        self.onOpenSettings = onOpenSettings
        self.onClosePopover = onClosePopover
        self.onQuit = onQuit
        self.fixedNow = fixedNow
        _now = State(initialValue: fixedNow ?? Date())
    }

    private var calendar: Calendar { settings.effectiveCalendar }
    private var locale: Locale { settings.effectiveLocale }
    private var annotationOptions: CalendarAnnotationOptions {
        settings.annotationOptions(holidaysByDate: holidayStore.holidaysByDate)
    }
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(spacing: 0) {
            if let upNext = store.upNextEvent, upNext.meetingLink != nil {
                upNextBanner(upNext)
            }

            let hasWorldClocks = settings.showWorldClocks && !settings.worldClocks.isEmpty
            let hasLowerSections =
                settings.showEventsInPopover || hasWorldClocks
                || updater.state.availableUpdate != nil

            calendarSection
                .padding(.horizontal, 12)
                .padding(.top, 11)
                .padding(.bottom, hasLowerSections ? 4 : 12)

            if settings.showEventsInPopover {
                eventsSection
            }

            if hasWorldClocks {
                worldClocksSection
                    .padding(.top, settings.showEventsInPopover ? 0 : 8)
            }

            if updater.state.availableUpdate != nil {
                updateBannerSection
            }
        }
        .frame(width: Design.popoverWidth)
        .preferredColorScheme(settings.appearance.colorScheme)
        .onReceive(clockTimer) { tick in
            if fixedNow == nil {
                now = tick
            }
        }
        .onAppear {
            now = fixedNow ?? Date()
            if settings.holidayRegions.contains(.cn) {
                holidayStore.ensureYears(containing: store.displayedMonth, calendar: calendar)
            }
        }
        .onChange(of: store.displayedMonth) { _, newValue in
            if settings.holidayRegions.contains(.cn) {
                holidayStore.ensureYears(containing: newValue, calendar: calendar)
            }
        }
    }

    private var softDivider: some View {
        SoftDebossedDivider()
    }

    // MARK: - Up Next Banner

    private func upNextBanner(_ event: CalendarEventItem) -> some View {
        let isNow = event.isHappeningNow(at: now)
        return HStack(spacing: 8) {
            Circle()
                .fill(SoftDesign.accent)
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(isNow ? L.t("Happening Now") : L.t("Up Next"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(SoftDesign.accent)
                    Text(relativeTimeLabel(for: event))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(SoftDesign.secondaryText)
                }
                Text(event.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SoftDesign.primaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let link = event.meetingLink {
                softJoinButton(link, isNow: isNow)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8.5)
        .background(SoftDesign.accentFill.opacity(isNow ? 0.12 : 0.08))
    }

    // MARK: - Calendar Month / Week Grid

    private var calendarSection: some View {
        let referenceMonth = calendarScope == .week ? store.selectedDate : store.displayedMonth
        let monthRows = CalendarGridBuilder.buildMonth(
            for: referenceMonth,
            calendar: calendar,
            today: now,
            annotations: annotationOptions
        )
        let visibleRows: [CalendarWeekRow]
        if calendarScope == .week {
            if let activeWeek = monthRows.first(where: { row in
                row.days.contains { calendar.isDate($0.date, inSameDayAs: store.selectedDate) }
            }) {
                visibleRows = [activeWeek]
            } else {
                visibleRows = Array(monthRows.prefix(1))
            }
        } else {
            visibleRows = monthRows
        }
        let weekdays = CalendarGridBuilder.weekdaySymbols(calendar: calendar)

        return VStack(spacing: 8) {
            headerRow

            SoftInsetSurface(cornerRadius: SoftDesign.panelRadius, depth: .deep) {
                VStack(spacing: 5) {
                    HStack(spacing: 1) {
                        if settings.showCalendarWeekNumbers {
                            Text(L.t("Week"))
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundStyle(SoftDesign.tertiaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(width: 24)
                        }
                        ForEach(Array(weekdays.enumerated()), id: \.offset) { index, sym in
                            Text(sym)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(
                                    isWeekendColumn(index)
                                        ? SoftDesign.accent : SoftDesign.secondaryText
                                )
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.top, 1)

                    VStack(spacing: 2) {
                        ForEach(visibleRows) { row in
                            let rowHasLabels = row.days.contains { $0.label != nil }
                            HStack(spacing: 1) {
                                if settings.showCalendarWeekNumbers {
                                    Text("\(row.weekNumber)")
                                        .font(
                                            .system(
                                                size: 9.5, weight: .regular, design: .monospaced)
                                        )
                                        .foregroundStyle(SoftDesign.tertiaryText)
                                        .frame(width: 24)
                                }
                                ForEach(row.days) { cell in
                                    dayCellView(cell, reserveLabelSpace: rowHasLabels)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 7) {
            // Recessed Week / Month segmented toggle matching the reference Soft UI silhouette.
            SoftInsetSurface(cornerRadius: 12.5, depth: .shallow) {
                HStack(spacing: 2) {
                    scopeSegmentButton(L.t("Week"), scope: .week)
                    scopeSegmentButton(L.t("Month"), scope: .month)
                }
                .padding(.horizontal, 3)
                .padding(.vertical, 2.5)
            }

            Spacer(minLength: 4)

            // Unified raised ‹ Today › pill: contrasts cleanly with the recessed Week/Month track.
            HStack(spacing: 0) {
                softNavChevronButton(
                    "chevron.left",
                    help: calendarScope == .week ? L.t("Previous Week") : L.t("Previous Month")
                ) {
                    navigateCalendar(by: -1)
                }

                Rectangle()
                    .fill(SoftDesign.hairline.opacity(isDark ? 0.7 : 0.85))
                    .frame(width: 0.5, height: 11)

                softPillButton(L.t("Today")) {
                    store.jumpToToday()
                }

                Rectangle()
                    .fill(SoftDesign.hairline.opacity(isDark ? 0.7 : 0.85))
                    .frame(width: 0.5, height: 11)

                softNavChevronButton(
                    "chevron.right",
                    help: calendarScope == .week ? L.t("Next Week") : L.t("Next Month")
                ) {
                    navigateCalendar(by: 1)
                }
            }
            .padding(.horizontal, 2)
            .frame(height: 25)
            .background(SoftRaisedBackground(cornerRadius: 12.5, level: .standard))

            softMoreMenu
        }
    }

    private func scopeSegmentButton(_ title: String, scope: CalendarScope) -> some View {
        let isActive = calendarScope == scope
        return Button {
            // Switch scope without SwiftUI row-height animation so the NSPanel resizes
            // atomically with its top edge locked under the menu bar.
            calendarScope = scope
        } label: {
            Text(title)
                .font(
                    .system(
                        size: 11,
                        weight: isActive ? .semibold : .medium,
                        design: .rounded
                    )
                )
                .foregroundStyle(isActive ? SoftDesign.primaryText : SoftDesign.secondaryText)
                .padding(.horizontal, 10)
                .frame(height: 20)
                .background {
                    if isActive {
                        SoftRaisedBackground(cornerRadius: 10, level: .compact)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .withoutFocusRing()
    }

    private func navigateCalendar(by delta: Int) {
        if calendarScope == .week {
            if let next = calendar.date(byAdding: .weekOfYear, value: delta, to: store.selectedDate)
            {
                store.selectDate(next)
            }
        } else {
            store.navigateMonth(by: delta)
        }
    }

    private func softNavChevronButton(_ symbol: String, help: String, action: @escaping () -> Void)
        -> some View
    {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(SoftDesign.secondaryText)
                .frame(width: 21, height: 25)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .withoutFocusRing()
        .help(help)
    }

    private func softPillButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(SoftDesign.primaryText)
                .padding(.horizontal, 8)
                .frame(height: 25)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .withoutFocusRing()
    }

    private func softActionButton(
        _ title: String,
        prominent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let accentGradient = LinearGradient(
            colors: isDark
                ? [Color(hex: 0xFF8857), Color(hex: 0xE6612C)]
                : [Color(hex: 0xF5733D), Color(hex: 0xDC501B)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        return Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(prominent ? SoftDesign.accentForeground : SoftDesign.primaryText)
                .padding(.horizontal, 9.5)
                .padding(.vertical, 4.5)
                .background(
                    SoftRaisedBackground(
                        cornerRadius: 8.5,
                        level: prominent ? .standard : .compact,
                        solidFill: prominent ? accentGradient : nil
                    )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .withoutFocusRing()
    }

    private func softJoinButton(_ link: MeetingLink, isNow: Bool) -> some View {
        let liveGradient = LinearGradient(
            colors: isDark
                ? [Color(hex: 0xFF834F), Color(hex: 0xE65E2B)]
                : [Color(hex: 0xF37043), Color(hex: 0xDC5328)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        return Button {
            joinMeeting(link.url)
        } label: {
            Label(L.t(link.provider.shortJoinTitleKey), systemImage: link.provider.symbolName)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isNow ? Color.white : SoftDesign.accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(
                    SoftRaisedBackground(
                        cornerRadius: 9,
                        level: .standard,
                        solidFill: isNow ? liveGradient : nil
                    )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .withoutFocusRing()
        .help(link.url.absoluteString)
    }

    private var softMoreMenu: some View {
        Menu {
            Button {
                onOpenSettings()
            } label: {
                Label(L.t("Settings…"), systemImage: "gearshape")
            }
            .keyboardShortcut(",", modifiers: .command)

            if let info = updater.state.availableUpdate {
                Button {
                    onClosePopover()
                    UpdateWindowController.shared.show(info)
                } label: {
                    Label(L.f("Update to v%@…", info.version), systemImage: "arrow.down.circle")
                }
            } else {
                Button {
                    onClosePopover()
                    SettingsWindowController.shared.showGeneralTab()
                    Updater.shared.checkNow(openWindowIfAvailable: true)
                } label: {
                    Label(L.t("Check for Updates…"), systemImage: "arrow.down.circle")
                }
            }

            Button {
                if let url = NSWorkspace.shared.urlForApplication(
                    withBundleIdentifier: "com.apple.iCal")
                {
                    NSWorkspace.shared.openApplication(
                        at: url, configuration: NSWorkspace.OpenConfiguration())
                    onClosePopover()
                }
            } label: {
                Label(L.t("Open Calendar App"), systemImage: "calendar")
            }

            Button {
                reminderStore.openRemindersApp()
                onClosePopover()
            } label: {
                Label(L.t("Open Reminders App"), systemImage: "checklist")
            }

            Button {
                store.reloadAll()
                reminderStore.reloadAll()
            } label: {
                Label(L.t("Refresh"), systemImage: "arrow.clockwise")
            }

            Divider()

            Button(role: .destructive) {
                onQuit()
            } label: {
                Label(L.t("Quit Kalo"), systemImage: "power")
            }
            .keyboardShortcut("q", modifiers: .command)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SoftDesign.secondaryText)
                .frame(width: 25, height: 25)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 25, height: 25)
        .background(SoftRaisedBackground(cornerRadius: 12.5, level: .standard))
        .help(L.t("More Options"))
    }

    private func isWeekendColumn(_ index: Int) -> Bool {
        let weekday = ((calendar.firstWeekday - 1 + index) % 7) + 1
        return weekday == 1 || weekday == 7
    }

    private func dayCellView(_ cell: CalendarDayCell, reserveLabelSpace: Bool) -> some View {
        let isSelected = calendar.isDate(cell.date, inSameDayAs: store.selectedDate)
        let eventDots = store.dotColors(on: cell.date)
        let reminderDots =
            (settings.showRemindersInPopover && settings.showReminderIndicatorsInCalendar
                && isRemindersActive)
            ? reminderStore.indicatorColors(on: cell.date)
            : []
        let indicators = ReminderOrganizer.composeDayIndicators(
            eventColors: eventDots,
            reminderColors: reminderDots,
            limit: 3
        )

        return Button {
            store.selectDate(cell.date)
        } label: {
            VStack(spacing: 0.5) {
                ZStack {
                    if isSelected {
                        // Pillowy extruded soft tile casting a shadow onto the recessed well
                        // in both Light and Dark modes.
                        SoftRaisedBackground(cornerRadius: 8, level: .prominent)
                            .frame(width: 28, height: 21)
                    } else if cell.isToday {
                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                            .strokeBorder(SoftDesign.accent.opacity(0.75), lineWidth: 1.1)
                            .frame(width: 27, height: 20)
                    }

                    Text("\(cell.dayNumber)")
                        .font(
                            .system(
                                size: 11.5,
                                weight: isSelected ? .bold : (cell.isToday ? .semibold : .regular),
                                design: .rounded
                            )
                        )
                        .monospacedDigit()
                        .foregroundStyle(dayForeground(cell: cell, isSelected: isSelected))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 23)
                .overlay(alignment: .topTrailing) {
                    if let badge = cell.badge {
                        Text(badge.text(language: settings.uiLanguage))
                            .font(
                                .system(
                                    size: settings.uiLanguage == "zh-Hans" ? 6.0 : 5.0,
                                    weight: .bold,
                                    design: .rounded
                                )
                            )
                            .foregroundStyle(dayLabelColor(badge.kind))
                            .offset(x: 1, y: -2.5)
                    }
                }

                if reserveLabelSpace {
                    if let label = cell.label {
                        HStack(spacing: 1) {
                            Text(label.text)
                                .font(
                                    .system(
                                        size: 8.5,
                                        weight: label.kind == .holiday
                                            ? .semibold
                                            : (label.kind == .secondaryHoliday ? .medium : .regular)
                                    )
                                )
                                .foregroundStyle(dayLabelColor(label.kind))
                                .lineLimit(1)
                                .minimumScaleFactor(0.62)

                            if cell.extraHolidayCount > 0 {
                                Text("+\(cell.extraHolidayCount)")
                                    .font(.system(size: 6.5, weight: .bold))
                                    .foregroundStyle(Design.secondaryHolidayTint)
                                    .fixedSize()
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 10)
                        .opacity(cell.isInCurrentMonth ? 1 : 0.42)
                    } else {
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: 10)
                    }
                }

                HStack(spacing: 2) {
                    if indicators.isEmpty {
                        Color.clear.frame(width: 3.5, height: 3.5)
                    } else {
                        ForEach(Array(indicators.enumerated()), id: \.offset) { _, ind in
                            if ind.kind == .event {
                                Circle()
                                    .fill(SoftDesign.accent)
                                    .frame(width: 3.5, height: 3.5)
                            } else {
                                Circle()
                                    .strokeBorder(SoftDesign.accent.opacity(0.85), lineWidth: 1.0)
                                    .frame(width: 4.0, height: 4.0)
                            }
                        }
                    }
                }
                .frame(height: 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .withoutFocusRing()
        .help(cell.tooltip ?? "")
    }

    private func dayForeground(cell: CalendarDayCell, isSelected: Bool) -> Color {
        if isSelected { return SoftDesign.accent }
        if cell.isToday { return SoftDesign.accent }
        if !cell.isInCurrentMonth { return SoftDesign.tertiaryText }
        return SoftDesign.primaryText
    }

    private func dayLabelColor(_ kind: CalendarDayLabel.Kind) -> Color {
        switch kind {
        case .holiday: return Design.festivalRed
        case .secondaryHoliday: return Design.secondaryHolidayTint
        case .workday: return Design.workdayOrange
        case .solarTerm: return Design.solarTermGreen
        case .lunar: return SoftDesign.tertiaryText
        }
    }

    // MARK: - Selected Day Events + Native Group Switch Dropdown

    private var calendarGroups: [(source: String, calendars: [CalendarSourceInfo])] {
        var order: [String] = []
        var map: [String: [CalendarSourceInfo]] = [:]
        for cal in store.calendars {
            let key = cal.sourceTitle.isEmpty ? L.t("Calendar") : cal.sourceTitle
            if map[key] == nil { order.append(key) }
            map[key, default: []].append(cal)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    private var activeGroupLabel: String {
        if let active = settings.activeCalendarGroup, !active.isEmpty {
            return active
        }
        return L.t("All")
    }

    private var isGroupFiltered: Bool {
        settings.activeCalendarGroup != nil
    }

    private var isRemindersActive: Bool {
        settings.showRemindersInPopover
            && (settings.useSampleEvents || reminderStore.authState == .authorized)
    }

    private var shouldShowRemindersConnectBar: Bool {
        settings.showRemindersInPopover && !settings.useSampleEvents
            && reminderStore.authState != .authorized
    }

    private var eventsSection: some View {
        let calendarReady = settings.useSampleEvents || store.authState == .authorized
        let dayEvents = calendarReady ? store.events(on: store.selectedDate) : []
        let dayReminders =
            isRemindersActive ? reminderStore.reminders(on: store.selectedDate, today: now) : []
        let undated =
            (isRemindersActive && settings.showUndatedReminders)
            ? reminderStore.undatedReminders : []

        let visibleReminderRows = isRemindersCollapsed ? 0 : dayReminders.count
        let visibleUndatedRows = isUndatedCollapsed ? 0 : undated.count
        let estimatedRows =
            dayEvents.count
            + visibleReminderRows
            + (dayReminders.isEmpty ? 0 : (settings.remindersLayout == .separate ? 1 : 0))
            + (undated.isEmpty ? 0 : 1 + visibleUndatedRows)
        let needsScroll = estimatedRows > 5
        let isEmptyAll =
            calendarReady && dayEvents.isEmpty && dayReminders.isEmpty && undated.isEmpty

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 6) {
                if !selectedDayHolidays.isEmpty {
                    selectedDayHolidayStrip(selectedDayHolidays)
                } else {
                    Text(selectedDateHeading(for: store.selectedDate))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(SoftDesign.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if settings.useSampleEvents {
                    softActionButton(L.t("Exit Sample")) {
                        settings.useSampleEvents = false
                        store.reloadAll()
                        reminderStore.reloadAll()
                    }
                }

                if !store.calendars.isEmpty {
                    calendarGroupMenu
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 9)
            .padding(.bottom, 8)

            if !calendarReady {
                permissionCard
                    .padding(.horizontal, 12)
                    .padding(.bottom, (dayReminders.isEmpty && undated.isEmpty) ? 10 : 8)
            }

            if isEmptyAll {
                SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                    VStack(spacing: 6) {
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SoftDesign.accent.opacity(0.9))
                            .frame(width: 28, height: 28)
                            .background(SoftRaisedBackground(cornerRadius: 14, level: .compact))

                        VStack(spacing: 2) {
                            Text(
                                isRemindersActive
                                    ? L.t("No Events or Reminders") : L.t("No Events")
                            )
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(SoftDesign.primaryText.opacity(0.86))
                            Text(L.t("Enjoy your free day"))
                                .font(.system(size: 10.5, design: .rounded))
                                .foregroundStyle(SoftDesign.tertiaryText)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            } else if !dayEvents.isEmpty || !dayReminders.isEmpty || !undated.isEmpty {
                let isGrouped = settings.eventListStyle == .grouped
                let scrollHeight: CGFloat = isGrouped ? 224 : 242
                let isSingleTray =
                    isGrouped
                    && ((settings.remindersLayout == .merged && undated.isEmpty)
                        || (settings.remindersLayout == .separate && dayReminders.isEmpty
                            && undated.isEmpty))

                if needsScroll && isSingleTray {
                    SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                        ScrollView(.vertical, showsIndicators: false) {
                            singleTrayRows(dayEvents: dayEvents, dayReminders: dayReminders)
                                .background(ScrollViewScrollerHider())
                        }
                        .scrollIndicators(.never)
                        .frame(height: scrollHeight)
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius: SoftDesign.cardRadius, style: .continuous))
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                } else if needsScroll {
                    let agendaBody = agendaListContent(
                        dayEvents: dayEvents,
                        dayReminders: dayReminders,
                        undated: undated
                    )
                    ScrollView(.vertical, showsIndicators: false) {
                        agendaBody
                            .background(ScrollViewScrollerHider())
                    }
                    .scrollIndicators(.never)
                    .frame(height: scrollHeight)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: SoftDesign.cardRadius, style: .continuous))
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                } else {
                    agendaListContent(
                        dayEvents: dayEvents,
                        dayReminders: dayReminders,
                        undated: undated
                    )
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                }
            }

            if shouldShowRemindersConnectBar {
                remindersConnectBar
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
            }
        }
    }

    private var agendaRowDivider: some View {
        Rectangle()
            .fill(
                isDark
                    ? Color.white.opacity(0.06)
                    : SoftDesign.lightDeepShadowTint.opacity(0.28)
            )
            .frame(height: 0.75)
            .padding(.horizontal, 9.5)
    }

    @ViewBuilder
    private func singleTrayRows(
        dayEvents: [CalendarEventItem],
        dayReminders: [ReminderItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if settings.remindersLayout == .merged {
                let merged = ReminderOrganizer.mergeTimeline(
                    events: dayEvents,
                    reminders: dayReminders,
                    calendar: calendar,
                    today: now
                )
                ForEach(Array(merged.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 {
                        agendaRowDivider
                    }
                    switch entry {
                    case .event(let event):
                        eventRow(event)
                    case .reminder(let reminder):
                        reminderRow(reminder)
                    }
                }
            } else {
                ForEach(Array(dayEvents.enumerated()), id: \.element.id) { index, event in
                    if index > 0 {
                        agendaRowDivider
                    }
                    eventRow(event)
                }
            }
        }
    }

    private func softEventCard(_ event: CalendarEventItem) -> some View {
        let isNow = event.isHappeningNow(at: now)
        return SoftInsetSurface(
            cornerRadius: SoftDesign.cardRadius,
            depth: .medium,
            tint: isNow ? SoftDesign.accent.opacity(isDark ? 0.07 : 0.05) : nil
        ) {
            eventRow(event, showRowTint: false)
        }
    }

    private func softReminderCard(_ item: ReminderItem) -> some View {
        SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
            reminderRow(item)
        }
    }

    @ViewBuilder
    private func agendaListContent(
        dayEvents: [CalendarEventItem],
        dayReminders: [ReminderItem],
        undated: [ReminderItem]
    ) -> some View {
        let isGrouped = settings.eventListStyle == .grouped
        VStack(alignment: .leading, spacing: isGrouped ? 8 : 6.5) {
            if settings.remindersLayout == .merged {
                let merged = ReminderOrganizer.mergeTimeline(
                    events: dayEvents,
                    reminders: dayReminders,
                    calendar: calendar,
                    today: now
                )
                if !merged.isEmpty {
                    if isGrouped {
                        SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(merged.enumerated()), id: \.element.id) { index, entry in
                                    if index > 0 {
                                        agendaRowDivider
                                    }
                                    switch entry {
                                    case .event(let event):
                                        eventRow(event)
                                    case .reminder(let reminder):
                                        reminderRow(reminder)
                                    }
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: SoftDesign.cardRadius, style: .continuous))
                        }
                    } else {
                        ForEach(merged) { entry in
                            switch entry {
                            case .event(let event):
                                softEventCard(event)
                            case .reminder(let reminder):
                                softReminderCard(reminder)
                            }
                        }
                    }
                }
            } else {
                if !dayEvents.isEmpty {
                    if isGrouped {
                        SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(dayEvents.enumerated()), id: \.element.id) { index, event in
                                    if index > 0 {
                                        agendaRowDivider
                                    }
                                    eventRow(event)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: SoftDesign.cardRadius, style: .continuous))
                        }
                    } else {
                        ForEach(dayEvents) { event in
                            softEventCard(event)
                        }
                    }
                }

                if !dayReminders.isEmpty {
                    remindersSectionHeader(
                        title: L.t("Reminders"),
                        count: dayReminders.count,
                        isCollapsed: $isRemindersCollapsed
                    )
                    .padding(.top, dayEvents.isEmpty ? 0 : 2)

                    if !isRemindersCollapsed {
                        if isGrouped {
                            SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(Array(dayReminders.enumerated()), id: \.element.id) { index, reminder in
                                        if index > 0 {
                                            agendaRowDivider
                                        }
                                        reminderRow(reminder)
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: SoftDesign.cardRadius, style: .continuous))
                            }
                        } else {
                            ForEach(dayReminders) { reminder in
                                softReminderCard(reminder)
                            }
                        }
                    }
                }
            }

            if !undated.isEmpty {
                remindersSectionHeader(
                    title: L.t("No Due Date"),
                    count: undated.count,
                    isCollapsed: $isUndatedCollapsed
                )
                .padding(.top, (dayEvents.isEmpty && dayReminders.isEmpty) ? 0 : 2)

                if !isUndatedCollapsed {
                    if isGrouped {
                        SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(undated.enumerated()), id: \.element.id) { index, reminder in
                                    if index > 0 {
                                        agendaRowDivider
                                    }
                                    reminderRow(reminder)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: SoftDesign.cardRadius, style: .continuous))
                        }
                    } else {
                        ForEach(undated) { reminder in
                            softReminderCard(reminder)
                        }
                    }
                }
            }
        }
    }

    private func remindersSectionHeader(
        title: String,
        count: Int,
        isCollapsed: Binding<Bool>
    ) -> some View {
        HStack(spacing: 5) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    isCollapsed.wrappedValue.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isCollapsed.wrappedValue ? "chevron.right" : "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(SoftDesign.tertiaryText)
                        .frame(width: 10)
                    Text(title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(SoftDesign.secondaryText)
                    if count > 0 {
                        Text("\(count)")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(SoftDesign.secondaryText)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(SoftDesign.controlFill, in: Capsule())
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .withoutFocusRing()

            Spacer(minLength: 4)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 1)
    }

    private func reminderRow(_ item: ReminderItem) -> some View {
        let isExpanded = expandedReminderID == item.id
        let visuallyCompleted = reminderStore.isVisuallyCompleted(item)
        let isPendingHide = reminderStore.pendingCompletionIDs.contains(item.id)
        let isPastDay =
            !visuallyCompleted
            && ReminderOrganizer.isPastDueDay(item, today: now, calendar: calendar)
        let isOverdue =
            !visuallyCompleted && ReminderOrganizer.isOverdue(item, now: now, calendar: calendar)
        let accent = Design.readableEventColor(item.listColor)

        return VStack(alignment: .leading, spacing: 6.5) {
            HStack(alignment: .center, spacing: 7) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            reminderStore.toggleCompletion(item)
                        }
                    } label: {
                        ZStack {
                            if visuallyCompleted {
                                Circle()
                                    .fill(accent)
                                    .frame(width: 14, height: 14)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(.white)
                            } else {
                                Circle()
                                    .strokeBorder(accent, lineWidth: 1.5)
                                    .frame(width: 14, height: 14)
                            }
                        }
                        .frame(width: 20, height: 22)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .withoutFocusRing()

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.system(size: 12, weight: .medium))
                            .strikethrough(visuallyCompleted, color: .secondary)
                            .foregroundStyle(
                                visuallyCompleted
                                    ? SoftDesign.secondaryText : SoftDesign.primaryText
                            )
                            .lineLimit(isExpanded ? 3 : 1)

                        HStack(spacing: 5) {
                            if isPastDay, let due = item.dueDate {
                                Text(L.t("Overdue"))
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 4.5)
                                    .padding(.vertical, 0.5)
                                    .background(Design.festivalRed, in: Capsule())

                                Text(reminderOverdueDateText(due, hasTime: item.hasDueTime))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Design.festivalRed)
                                    .lineLimit(1)
                            } else if let due = item.dueDate, item.hasDueTime {
                                Text(formattedReminderTime(due))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(
                                        isOverdue
                                            ? Design.festivalRed
                                            : (visuallyCompleted
                                                ? SoftDesign.tertiaryText
                                                : SoftDesign.secondaryText))
                                Text("· \(item.listTitle)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(SoftDesign.tertiaryText)
                                    .lineLimit(1)
                            } else if item.dueDate != nil {
                                Text(L.t("All-day"))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(
                                        visuallyCompleted
                                            ? SoftDesign.tertiaryText : SoftDesign.secondaryText)
                                Text("· \(item.listTitle)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(SoftDesign.tertiaryText)
                                    .lineLimit(1)
                            } else {
                                Text(item.listTitle)
                                    .font(.system(size: 10))
                                    .foregroundStyle(SoftDesign.tertiaryText)
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    if isPendingHide {
                        softActionButton(L.t("Undo")) {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                reminderStore.toggleCompletion(item)
                            }
                        }
                    } else if let badge = item.priority.badgeText, !visuallyCompleted {
                        Text(badge)
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(
                                item.priority == .high ? Design.festivalRed : Design.workdayOrange)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        expandedReminderID = isExpanded ? nil : item.id
                    }
                }

                if isExpanded {
                    VStack(alignment: .leading, spacing: 6.5) {
                        Label(item.listTitle, systemImage: "checklist")
                            .font(.system(size: 10))
                            .foregroundStyle(SoftDesign.secondaryText)
                            .lineLimit(1)

                        if let notes = item.notes?.trimmingCharacters(in: .whitespacesAndNewlines),
                            !notes.isEmpty
                        {
                            Text(notes)
                                .font(.system(size: 10))
                                .foregroundStyle(SoftDesign.secondaryText)
                                .lineLimit(3)
                                .padding(6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    SoftDesign.controlFill,
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }

                        HStack(spacing: 6) {
                            if let url = item.url {
                                Button {
                                    NSWorkspace.shared.open(url)
                                    onClosePopover()
                                } label: {
                                    Label(url.host ?? url.absoluteString, systemImage: "link")
                                        .font(.system(size: 10))
                                        .lineLimit(1)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                                .tint(SoftDesign.accent)
                            }

                            if !item.isSample {
                                Button {
                                    reminderStore.openReminderInRemindersApp(item)
                                    onClosePopover()
                                } label: {
                                    Label(
                                        L.t("Open in Reminders"),
                                        systemImage: "arrow.up.forward.app"
                                    )
                                    .font(.system(size: 10))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                                .tint(SoftDesign.accent)
                            }
                        }
                    }
                    .padding(.leading, 27)
                    .padding(.top, 2)
                }
        }
        .padding(.horizontal, 9.5)
        .padding(.vertical, 7)
        .opacity(visuallyCompleted ? 0.62 : 1)
    }

    private var remindersConnectBar: some View {
        let isDenied = reminderStore.authState == .denied || reminderStore.authState == .restricted
        return SoftInsetSurface(cornerRadius: SoftDesign.cardRadius) {
            HStack(spacing: 7) {
                Image(systemName: "checklist")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(isDenied ? Color.orange : SoftDesign.accent)

                Text(isDenied ? L.t("Reminders Access Denied") : L.t("Connect Apple Reminders"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(SoftDesign.secondaryText)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isDenied {
                    softActionButton(L.t("Settings")) {
                        reminderStore.openRemindersPrivacySettings()
                    }
                } else {
                    softActionButton(L.t("Allow"), prominent: true) {
                        reminderStore.requestAccess()
                    }
                }

                Button {
                    settings.showRemindersInPopover = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(SoftDesign.tertiaryText)
                        .frame(width: 16, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .withoutFocusRing()
                .help(L.t("Dismiss"))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
        }
    }

    private func formattedReminderTime(_ date: Date) -> String {
        let f = PopoverFormatCache.timeFormatter(
            locale: locale, calendar: calendar, use24h: settings.use24HourClock, timeZone: .current)
        return f.string(from: date)
    }

    private func reminderOverdueDateText(_ date: Date, hasTime: Bool) -> String {
        let dayPart: String
        if calendar.isDateInYesterday(date) {
            dayPart = L.t("Yesterday")
        } else {
            dayPart = PopoverFormatCache.shortDate(for: date, locale: locale, calendar: calendar)
        }
        if hasTime {
            return "\(dayPart) \(formattedReminderTime(date))"
        }
        return dayPart
    }

    private var calendarGroupMenu: some View {
        let groups = calendarGroups
        return Menu {
            Button {
                settings.activeCalendarGroup = nil
                store.reloadAll()
            } label: {
                if settings.activeCalendarGroup == nil {
                    Label(L.t("All Calendars"), systemImage: "checkmark")
                } else {
                    Text(L.t("All Calendars"))
                }
            }

            if groups.count > 1 {
                Divider()
                ForEach(groups, id: \.source) { group in
                    Button {
                        settings.activeCalendarGroup = group.source
                        store.reloadAll()
                    } label: {
                        if settings.activeCalendarGroup == group.source {
                            Label(group.source, systemImage: "checkmark")
                        } else {
                            Text(group.source)
                        }
                    }
                }
            }

            Divider()

            Menu(L.t("Customize Calendars")) {
                ForEach(groups, id: \.source) { group in
                    Section(group.source) {
                        ForEach(group.calendars) { cal in
                            let enabled = settings.isCalendarEnabled(cal.id)
                            Button {
                                settings.setCalendarEnabled(cal.id, enabled: !enabled)
                                store.reloadAll()
                            } label: {
                                if enabled {
                                    Label(cal.title, systemImage: "checkmark")
                                } else {
                                    Text(cal.title)
                                }
                            }
                        }
                    }
                }
            }

            Button(L.t("Manage in Settings…")) {
                onOpenSettings()
            }
        } label: {
            HStack(spacing: 3.5) {
                Text(activeGroupLabel)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(
                isGroupFiltered ? SoftDesign.accent : SoftDesign.primaryText.opacity(0.85)
            )
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .background(SoftRaisedBackground(cornerRadius: 11, level: .standard))
        .help(L.t("Filter Calendars"))
    }

    // MARK: - Permission Card & Event Row

    private var permissionCard: some View {
        SoftInsetSurface(cornerRadius: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(
                        systemName: store.authState == .denied
                            ? "calendar.badge.exclamationmark" : "calendar.badge.plus"
                    )
                    .font(.system(size: 16))
                    .foregroundStyle(store.authState == .denied ? .orange : SoftDesign.accent)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            store.authState == .denied
                                ? L.t("Calendar Access Denied") : L.t("Calendar Access Needed")
                        )
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SoftDesign.primaryText)
                        Text(
                            store.authState == .denied
                                ? L.t(
                                    "Enable Kalo in System Settings › Privacy & Security › Calendars."
                                )
                                : L.t(
                                    "Grant access so Kalo can show your daily events and one-click meeting join buttons."
                                )
                        )
                        .font(.system(size: 10.5))
                        .foregroundStyle(SoftDesign.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }

                HStack(spacing: 6) {
                    if store.authState == .denied || store.authState == .restricted {
                        softActionButton(L.t("Open System Settings"), prominent: true) {
                            store.openCalendarPrivacySettings()
                        }
                    } else {
                        softActionButton(L.t("Grant Calendar Access"), prominent: true) {
                            store.requestAccess()
                        }
                    }

                    softActionButton(L.t("Preview with Sample Events")) {
                        settings.useSampleEvents = true
                        store.reloadAll()
                        reminderStore.reloadAll()
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func eventRow(_ event: CalendarEventItem, showRowTint: Bool = true) -> some View {
        let isExpanded = expandedEventID == event.id
        let isNow = event.isHappeningNow(at: now)
        let isPast =
            calendar.isDate(store.selectedDate, inSameDayAs: now)
            && !event.isAllDay
            && event.endDate <= now

        return VStack(alignment: .leading, spacing: 6.5) {
            HStack(alignment: .center, spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Design.readableEventColor(event.calendarColor))
                    .frame(width: 3, height: 26)
                    .opacity(isPast ? 0.55 : 1)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title)
                            .font(.system(size: 12, weight: .medium))
                            .strikethrough(event.isDeclined, color: .secondary)
                            .foregroundStyle(
                                isPast ? SoftDesign.secondaryText : SoftDesign.primaryText
                            )
                            .lineLimit(isExpanded ? 3 : 1)

                        HStack(spacing: 5) {
                            Text(timeRangeText(for: event))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(
                                    isPast ? SoftDesign.tertiaryText : SoftDesign.secondaryText)

                            if isNow {
                                Text(L.t("Now"))
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(SoftDesign.accentForeground)
                                    .padding(.horizontal, 4.5)
                                    .padding(.vertical, 0.5)
                                    .background(SoftDesign.accentFill, in: Capsule())
                            } else if !event.isAllDay && !isPast
                                && calendar.isDateInToday(event.startDate)
                            {
                                let rel = relativeTimeLabel(for: event)
                                if !rel.isEmpty {
                                    Text(rel)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(SoftDesign.accent)
                                }
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    if let link = event.meetingLink {
                        softJoinButton(link, isNow: isNow)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        expandedEventID = isExpanded ? nil : event.id
                    }
                }

                if isExpanded {
                    VStack(alignment: .leading, spacing: 6.5) {
                        HStack(spacing: 8) {
                            Label(event.calendarTitle, systemImage: "calendar")
                                .font(.system(size: 10))
                                .foregroundStyle(SoftDesign.secondaryText)
                                .lineLimit(1)

                            if event.attendeeCount > 0 {
                                Label(
                                    L.f("%d attendees", event.attendeeCount),
                                    systemImage: "person.2"
                                )
                                .font(.system(size: 10))
                                .foregroundStyle(SoftDesign.secondaryText)
                            }
                        }

                        if let loc = event.location?.trimmingCharacters(
                            in: .whitespacesAndNewlines), !loc.isEmpty
                        {
                            Label(loc, systemImage: "mappin.and.ellipse")
                                .font(.system(size: 10))
                                .foregroundStyle(SoftDesign.secondaryText)
                                .lineLimit(2)
                        }

                        if let notes = event.notes?.trimmingCharacters(in: .whitespacesAndNewlines),
                            !notes.isEmpty
                        {
                            Text(notes)
                                .font(.system(size: 10))
                                .foregroundStyle(SoftDesign.secondaryText)
                                .lineLimit(3)
                                .padding(6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    SoftDesign.controlFill,
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }

                        HStack(spacing: 6) {
                            if let link = event.meetingLink {
                                Button {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(
                                        link.url.absoluteString, forType: .string)
                                    copiedEventID = event.id
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                        if copiedEventID == event.id { copiedEventID = nil }
                                    }
                                } label: {
                                    Label(
                                        copiedEventID == event.id
                                            ? L.t("Link Copied") : L.t("Copy Meeting Link"),
                                        systemImage: copiedEventID == event.id
                                            ? "checkmark" : "doc.on.doc"
                                    )
                                    .font(.system(size: 10))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                                .tint(SoftDesign.accent)
                            }

                            if !event.isSample {
                                Button {
                                    store.openEventInCalendarApp(event)
                                    onClosePopover()
                                } label: {
                                    Label(
                                        L.t("Open in Calendar"), systemImage: "arrow.up.forward.app"
                                    )
                                    .font(.system(size: 10))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                                .tint(SoftDesign.accent)
                            }
                        }
                    }
                    .padding(.leading, 10)
                    .padding(.top, 2)
                }
        }
        .padding(.horizontal, 9.5)
        .padding(.vertical, 7.5)
        .background(
            showRowTint && isNow ? SoftDesign.accent.opacity(isDark ? 0.08 : 0.06) : Color.clear
        )
    }

    // MARK: - Vertical World Clocks

    @ViewBuilder
    private var worldClocksSection: some View {
        let rowsContent = VStack(spacing: 2) {
            ForEach(Array(settings.worldClocks.enumerated()), id: \.element.id) { _, clock in
                worldClockRow(clock)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)

        Group {
            if settings.worldClocks.count > 4 {
                SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                    ScrollView(.vertical, showsIndicators: false) {
                        rowsContent
                            .background(ScrollViewScrollerHider())
                    }
                    .scrollIndicators(.never)
                    .frame(height: 120)
                }
            } else {
                SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                    rowsContent
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 12)
    }

    private func worldClockRow(_ clock: WorldClockItem) -> some View {
        let tz = clock.timeZone
        let isDaytime = isDaytimeHour(in: tz)
        let cityHoliday = WorldHolidayEngine.worldClockHoliday(
            for: tz,
            now: now,
            chinaStatutoryByDate: holidayStore.holidaysByDate,
            language: settings.uiLanguage,
            nameStyle: settings.holidayNameStyle
        )

        return HStack(spacing: 8) {
            Image(systemName: isDaytime ? "sun.max.fill" : "moon.fill")
                .font(.system(size: 9))
                .foregroundStyle(isDaytime ? Design.clockDaySun : Design.clockNightMoon)
                .frame(width: 18, height: 18)
                .background(SoftRaisedBackground(cornerRadius: 9, level: .compact))

            Text(clock.displayName)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(SoftDesign.primaryText.opacity(0.92))
                .lineLimit(1)
                .layoutPriority(2)

            if let cityHoliday {
                Text(cityHoliday.shortName)
                    .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Design.festivalRed)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        SoftRaisedBackground(
                            cornerRadius: 8,
                            level: .compact,
                            accentTint: Design.festivalRed.opacity(isDark ? 0.14 : 0.08)
                        )
                    )
                    .help(cityHoliday.name)
            }

            Spacer(minLength: 4)

            Text(worldClockMetaLabel(for: tz))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(SoftDesign.tertiaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)

            Text(formattedTime(in: tz))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(SoftDesign.primaryText)
                .frame(minWidth: settings.use24HourClock ? 40 : 58, alignment: .trailing)
        }
        .frame(height: 26)
    }

    // MARK: - Software Update Strip

    @ViewBuilder
    private var updateBannerSection: some View {
        switch updater.state {
        case .available(let info):
            SoftInsetSurface(
                cornerRadius: SoftDesign.cardRadius,
                depth: .medium,
                tint: SoftDesign.accent.opacity(isDark ? 0.08 : 0.05)
            ) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(SoftDesign.accent)
                        .frame(width: 24, height: 24)
                        .background(SoftRaisedBackground(cornerRadius: 12, level: .compact))

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(L.t("Update Available"))
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(SoftDesign.primaryText)
                        Text("v\(info.version)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(SoftDesign.secondaryText)
                    }
                    Spacer(minLength: 4)
                    softActionButton(L.t("Update"), prominent: true) {
                        onClosePopover()
                        UpdateWindowController.shared.show(info)
                    }
                }
                .padding(.horizontal, 9.5)
                .padding(.vertical, 8)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

        case .downloading(let info, let progress):
            SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                Button {
                    onClosePopover()
                    UpdateWindowController.shared.show(info)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(L.f("Downloading v%@…", info.version))
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(SoftDesign.primaryText)
                            Spacer()
                            Text("\(Int(progress * 100))%")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(SoftDesign.secondaryText)
                        }
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .tint(SoftDesign.accent)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .withoutFocusRing()
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

        case .verifying(let info):
            SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                Button {
                    onClosePopover()
                    UpdateWindowController.shared.show(info)
                } label: {
                    HStack(spacing: 7) {
                        ProgressView()
                            .controlSize(.small)
                        Text(L.f("Verifying v%@…", info.version))
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(SoftDesign.secondaryText)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .withoutFocusRing()
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

        case .installing(let info):
            SoftInsetSurface(cornerRadius: SoftDesign.cardRadius, depth: .medium) {
                Button {
                    onClosePopover()
                    UpdateWindowController.shared.show(info)
                } label: {
                    HStack(spacing: 7) {
                        ProgressView()
                            .controlSize(.small)
                        Text(L.f("Installing v%@…", info.version))
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(SoftDesign.secondaryText)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .withoutFocusRing()
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

        default:
            EmptyView()
        }
    }

    // MARK: - Helpers

    private func joinMeeting(_ url: URL) {
        NSWorkspace.shared.open(url)
        onClosePopover()
    }

    private func monthTitle(for date: Date) -> String {
        PopoverFormatCache.monthTitle(for: date, locale: locale, calendar: calendar)
    }

    private var selectedDayAnnotation: CalendarDayAnnotation {
        CalendarAnnotations.annotation(
            for: store.selectedDate,
            calendar: calendar,
            options: annotationOptions
        )
    }

    private var selectedDayHolidays: [ResolvedDayHoliday] {
        selectedDayAnnotation.holidays
    }

    @ViewBuilder
    private func selectedDayHolidayStrip(_ holidays: [ResolvedDayHoliday]) -> some View {
        HolidayFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
            ForEach(holidays) { item in
                let tint = holidayPillTint(for: item)
                HStack(spacing: 4) {
                    Text(item.flagPrefix)
                        .font(.system(size: 9.5))
                    Text(item.name)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                    if item.isOffDayInPrimary && item.category != .adjustedWorkday {
                        Text(L.t("Off", language: settings.uiLanguage))
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .foregroundStyle(tint.opacity(0.9))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 0.5)
                            .background(tint.opacity(isDark ? 0.18 : 0.13), in: Capsule())
                    }
                }
                .padding(.horizontal, 8.5)
                .padding(.vertical, 3.5)
                .background(
                    SoftRaisedBackground(
                        cornerRadius: 10,
                        level: .compact,
                        accentTint: tint.opacity(isDark ? 0.12 : 0.07)
                    )
                )
            }
        }
    }

    private func holidayPillTint(for item: ResolvedDayHoliday) -> Color {
        switch item.category {
        case .adjustedWorkday:
            return Design.workdayOrange
        case .statutory, .traditional:
            return item.isPrimaryRegion ? Design.festivalRed : Design.secondaryHolidayTint
        case .custom:
            return Design.secondaryHolidayTint
        }
    }

    private func selectedDateHeading(for date: Date) -> String {
        let formatted = PopoverFormatCache.dayHeading(for: date, locale: locale, calendar: calendar)
        let base: String
        if calendar.isDateInToday(date) {
            base = "\(L.t("Today")) · \(formatted)"
        } else if calendar.isDateInTomorrow(date) {
            base = "\(L.t("Tomorrow")) · \(formatted)"
        } else if calendar.isDateInYesterday(date) {
            base = "\(L.t("Yesterday")) · \(formatted)"
        } else {
            base = formatted
        }
        let info = CalendarAnnotations.annotation(
            for: date, calendar: calendar, options: annotationOptions)
        var extras: [String] = []
        if let term = info.solarTerm, info.holidays.isEmpty {
            extras.append(term)
        }
        if let lunar = info.lunar {
            extras.append(lunar.monthDayName)
        }
        if !extras.isEmpty {
            return "\(base) · \(extras.joined(separator: " · "))"
        }
        return base
    }

    private func timeRangeText(for event: CalendarEventItem) -> String {
        PopoverFormatCache.eventTimeRange(
            for: event,
            locale: locale,
            calendar: calendar,
            use24h: settings.use24HourClock
        )
    }

    private func relativeTimeLabel(for event: CalendarEventItem) -> String {
        let diff = event.startDate.timeIntervalSince(now)
        if diff <= 0 { return "" }
        let minutes = Int(ceil(diff / 60))
        if minutes < 60 {
            return L.f("In %d min", minutes)
        }
        let hrs = minutes / 60
        let mins = minutes % 60
        if hrs > 6 { return "" }
        if mins == 0 {
            return L.f("In %d hr", hrs)
        }
        return L.f("In %d hr %d min", hrs, mins)
    }

    private func isDaytimeHour(in tz: TimeZone) -> Bool {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let hour = cal.component(.hour, from: now)
        return hour >= 6 && hour < 18
    }

    private func formattedTime(in tz: TimeZone) -> String {
        let f = PopoverFormatCache.timeFormatter(
            locale: locale, calendar: calendar, use24h: settings.use24HourClock, timeZone: tz)
        return f.string(from: now)
    }

    private func worldClockMetaLabel(for tz: TimeZone) -> String {
        let diffSeconds = tz.secondsFromGMT(for: now) - TimeZone.current.secondsFromGMT(for: now)
        let hours = diffSeconds / 3600
        let offsetStr: String
        if hours == 0 {
            offsetStr = "0h"
        } else if hours > 0 {
            offsetStr = "+\(hours)h"
        } else {
            offsetStr = "\(hours)h"
        }

        var localCal = Calendar(identifier: .gregorian)
        localCal.timeZone = .current
        var remoteCal = Calendar(identifier: .gregorian)
        remoteCal.timeZone = tz

        let localDay = localCal.dateComponents([.year, .month, .day], from: now)
        let remoteDay = remoteCal.dateComponents([.year, .month, .day], from: now)

        if let ld = localCal.date(from: localDay), let rd = localCal.date(from: remoteDay) {
            let dayDiff = localCal.dateComponents([.day], from: ld, to: rd).day ?? 0
            if dayDiff < 0 {
                return "\(L.t("Yesterday")) · \(offsetStr)"
            } else if dayDiff > 0 {
                return "\(L.t("Tomorrow")) · \(offsetStr)"
            }
        }
        return offsetStr
    }
}
