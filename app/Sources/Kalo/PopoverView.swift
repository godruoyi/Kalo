import AppKit
import Combine
import SwiftUI

struct ClassicPopoverView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var store: CalendarStore
    @ObservedObject var reminderStore: ReminderStore = .shared
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var holidayStore = HolidayStore.shared
    let onOpenSettings: () -> Void
    let onClosePopover: () -> Void
    let onQuit: () -> Void
    var fixedNow: Date? = nil

    @State private var expandedEventID: String?
    @State private var expandedReminderID: String?
    @State private var copiedEventID: String?
    @State private var isRemindersCollapsed: Bool = false
    @State private var isUndatedCollapsed: Bool = true
    @State private var now: Date

    // Popover shows minute-level times & countdowns — ticking every 15s avoids needless 1Hz SwiftUI diffs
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

    var body: some View {
        VStack(spacing: 0) {
            if let upNext = store.upNextEvent, upNext.meetingLink != nil {
                upNextBanner(upNext)
                Divider().opacity(0.8)
            }

            calendarSection
                .padding(.horizontal, 12)
                .padding(.top, 11)
                .padding(.bottom, 9)

            if settings.showEventsInPopover {
                Divider().opacity(0.8)
                eventsSection
            }

            if settings.showWorldClocks && !settings.worldClocks.isEmpty {
                Divider().opacity(0.8)
                worldClocksSection
            }

            if updater.state.availableUpdate != nil {
                Divider().opacity(0.8)
                updateBannerSection
            }
        }
        .frame(width: Design.popoverWidth)
        // Surface is drawn by PopoverChromeView so the panel matches the design tokens in every appearance.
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

    // MARK: - Up Next Banner

    private func upNextBanner(_ event: CalendarEventItem) -> some View {
        let isNow = event.isHappeningNow(at: now)
        return HStack(spacing: 8) {
            Circle()
                .fill(isNow ? Design.liveTextGreen : Design.readableEventColor(event.calendarColor))
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(isNow ? L.t("Happening Now") : L.t("Up Next"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(isNow ? Design.liveTextGreen : Color.accentColor)
                    Text(relativeTimeLabel(for: event))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Design.popoverSecondaryText)
                }
                Text(event.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let link = event.meetingLink {
                Button {
                    joinMeeting(link.url)
                } label: {
                    Label(L.t(link.provider.shortJoinTitleKey), systemImage: link.provider.symbolName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isNow ? Color.white : Design.accentForeground)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isNow ? Design.liveActionGreen : Color.accentColor)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .withoutFocusRing()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8.5)
        .background((isNow ? Design.liveActionGreen : Color.accentColor).opacity(0.10))
    }

    // MARK: - Calendar Month Grid

    private var calendarSection: some View {
        let rows = CalendarGridBuilder.buildMonth(
            for: store.displayedMonth,
            calendar: calendar,
            today: now,
            annotations: annotationOptions
        )
        let weekdays = CalendarGridBuilder.weekdaySymbols(calendar: calendar)

        return VStack(spacing: 7) {
            // Compact Month Header + Quiet Overflow Menu
            HStack(spacing: 4) {
                Text(monthTitle(for: store.displayedMonth))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                HStack(spacing: 1) {
                    Button {
                        store.navigateMonth(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 21, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Design.popoverSecondaryText)
                    .help(L.t("Previous Month"))

                    Button {
                        store.jumpToToday()
                    } label: {
                        Text(L.t("Today"))
                            .font(.system(size: 10.5, weight: .medium))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(Design.popoverControlFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(Design.popoverCardStroke, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.navigateMonth(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 21, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Design.popoverSecondaryText)
                    .help(L.t("Next Month"))
                }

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
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
                            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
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
                        .foregroundStyle(Design.popoverSecondaryText)
                        .frame(width: 22, height: 20)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 22)
                .help(L.t("More Options"))
            }

            // Weekday Header Row
            HStack(spacing: 1) {
                if settings.showCalendarWeekNumbers {
                    Text(L.t("Week"))
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(Design.popoverAuxiliaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(width: 24)
                }
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, sym in
                    Text(sym)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Design.popoverSecondaryText)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 1)

            // 6 Week Rows
            VStack(spacing: 2) {
                ForEach(rows) { row in
                    let rowHasLabels = row.days.contains { $0.label != nil }
                    HStack(spacing: 1) {
                        if settings.showCalendarWeekNumbers {
                            Text("\(row.weekNumber)")
                                .font(.system(size: 9.5, weight: .regular, design: .monospaced))
                                .foregroundStyle(Design.popoverAuxiliaryText)
                                .frame(width: 24)
                        }

                        ForEach(row.days) { cell in
                            dayCellView(cell, reserveLabelSpace: rowHasLabels)
                        }
                    }
                }
            }
        }
    }

    private func dayCellView(_ cell: CalendarDayCell, reserveLabelSpace: Bool) -> some View {
        let isSelected = calendar.isDate(cell.date, inSameDayAs: store.selectedDate)
        let eventDots = store.dotColors(on: cell.date)
        let reminderDots = (settings.showRemindersInPopover && settings.showReminderIndicatorsInCalendar && isRemindersActive)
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
                Text("\(cell.dayNumber)")
                    .font(.system(size: 11.5, weight: cell.isToday || isSelected ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(dayForeground(cell: cell, isSelected: isSelected))
                    .frame(width: 36, height: 18)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .fill(Color.accentColor)
                        } else if cell.isToday {
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .strokeBorder(Color.accentColor, lineWidth: 1.25)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if let badge = cell.badge {
                            Text(badge.text(language: settings.uiLanguage))
                                .font(.system(size: settings.uiLanguage == "zh-Hans" ? 6.5 : 5.2, weight: .bold))
                                .foregroundStyle(isSelected ? Color.white : dayLabelColor(badge.kind))
                                .padding(.top, 0.5)
                                .padding(.trailing, 1.5)
                        }
                    }

                if reserveLabelSpace {
                    if let label = cell.label {
                        HStack(spacing: 1) {
                            Text(label.text)
                                .font(.system(size: 8.5, weight: label.kind == .holiday ? .semibold : (label.kind == .secondaryHoliday ? .medium : .regular)))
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
                            let color = isSelected ? Color.accentColor : Design.readableEventColor(ind.color)
                            if ind.kind == .event {
                                Circle()
                                    .fill(color)
                                    .frame(width: 3.5, height: 3.5)
                            } else {
                                Circle()
                                    .strokeBorder(color, lineWidth: 1.05)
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
        if isSelected { return Design.accentForeground }
        if cell.isToday { return .accentColor }
        if !cell.isInCurrentMonth { return Design.popoverTertiaryText }
        if cell.isWeekend { return Design.popoverSecondaryText }
        return .primary
    }

    private func dayLabelColor(_ kind: CalendarDayLabel.Kind) -> Color {
        switch kind {
        case .holiday: return Design.festivalRed
        case .secondaryHoliday: return Design.secondaryHolidayTint
        case .workday: return Design.workdayOrange
        case .solarTerm: return Design.solarTermGreen
        case .lunar: return Design.popoverAuxiliaryText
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
        settings.showRemindersInPopover && (settings.useSampleEvents || reminderStore.authState == .authorized)
    }

    private var shouldShowRemindersConnectBar: Bool {
        settings.showRemindersInPopover && !settings.useSampleEvents && reminderStore.authState != .authorized
    }

    private var eventsSection: some View {
        let calendarReady = settings.useSampleEvents || store.authState == .authorized
        let dayEvents = calendarReady ? store.events(on: store.selectedDate) : []
        let dayReminders = isRemindersActive ? reminderStore.reminders(on: store.selectedDate, today: now) : []
        let undated = (isRemindersActive && settings.showUndatedReminders) ? reminderStore.undatedReminders : []

        let visibleReminderRows = isRemindersCollapsed ? 0 : dayReminders.count
        let visibleUndatedRows = isUndatedCollapsed ? 0 : undated.count
        let estimatedRows = dayEvents.count
            + visibleReminderRows
            + (dayReminders.isEmpty ? 0 : (settings.remindersLayout == .separate ? 1 : 0))
            + (undated.isEmpty ? 0 : 1 + visibleUndatedRows)
        let needsScroll = estimatedRows > 5
        let isEmptyAll = calendarReady && dayEvents.isEmpty && dayReminders.isEmpty && undated.isEmpty

        return VStack(alignment: .leading, spacing: 0) {
            // Selected Day Subheader (or Holiday Strip when present) + Group Dropdown Menu
            HStack(alignment: .center, spacing: 6) {
                if !selectedDayHolidays.isEmpty {
                    selectedDayHolidayStrip(selectedDayHolidays)
                } else {
                    Text(selectedDateHeading(for: store.selectedDate))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Design.popoverSecondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if settings.useSampleEvents {
                    Button {
                        settings.useSampleEvents = false
                        store.reloadAll()
                        reminderStore.reloadAll()
                    } label: {
                        Text(L.t("Exit Sample"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if !store.calendars.isEmpty {
                    calendarGroupMenu
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 7)

            if !calendarReady {
                permissionCard
                    .padding(.horizontal, 12)
                    .padding(.bottom, (dayReminders.isEmpty && undated.isEmpty) ? 10 : 8)
            }

            if isEmptyAll {
                classicGroupedTray {
                    HStack(spacing: 9) {
                        Image(systemName: "calendar")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(Design.popoverAuxiliaryText)
                            .frame(width: 20)

                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(
                                isRemindersActive
                                    ? L.t("No Events or Reminders") : L.t("No Events")
                            )
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Design.popoverSecondaryText)
                            Text(L.t("Enjoy your free day"))
                                .font(.system(size: 10))
                                .foregroundStyle(Design.popoverAuxiliaryText)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            } else if !dayEvents.isEmpty || !dayReminders.isEmpty || !undated.isEmpty {
                let isGrouped = settings.eventListStyle == .grouped
                let scrollHeight: CGFloat = isGrouped ? 214 : 224
                let isSingleTray =
                    isGrouped
                    && ((settings.remindersLayout == .merged && undated.isEmpty)
                        || (settings.remindersLayout == .separate && dayReminders.isEmpty
                            && undated.isEmpty))

                if needsScroll && isSingleTray {
                    classicGroupedTray {
                        ScrollView(.vertical, showsIndicators: false) {
                            classicSingleTrayRows(dayEvents: dayEvents, dayReminders: dayReminders)
                                .background(ScrollViewScrollerHider())
                        }
                        .scrollIndicators(.never)
                        .frame(height: scrollHeight)
                    }
                    .padding(.horizontal, 10)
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
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                } else {
                    agendaListContent(
                        dayEvents: dayEvents,
                        dayReminders: dayReminders,
                        undated: undated
                    )
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                }
            }

            if shouldShowRemindersConnectBar {
                remindersConnectBar
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
            }
        }
    }

    private var classicAgendaDivider: some View {
        Rectangle()
            .fill(Design.popoverHairline)
            .frame(height: 0.75)
            .padding(.horizontal, 8)
    }

    private func classicGroupedTray<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Design.popoverCardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Design.popoverCardStroke, lineWidth: 1)
            )
    }

    @ViewBuilder
    private func classicSingleTrayRows(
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
                        classicAgendaDivider
                    }
                    switch entry {
                    case .event(let event):
                        eventRow(event, inGroupedContainer: true)
                    case .reminder(let reminder):
                        reminderRow(reminder, inGroupedContainer: true)
                    }
                }
            } else {
                ForEach(Array(dayEvents.enumerated()), id: \.element.id) { index, event in
                    if index > 0 {
                        classicAgendaDivider
                    }
                    eventRow(event, inGroupedContainer: true)
                }
            }
        }
    }

    @ViewBuilder
    private func agendaListContent(
        dayEvents: [CalendarEventItem],
        dayReminders: [ReminderItem],
        undated: [ReminderItem]
    ) -> some View {
        let isGrouped = settings.eventListStyle == .grouped
        VStack(alignment: .leading, spacing: isGrouped ? 7 : 5) {
            if settings.remindersLayout == .merged {
                let merged = ReminderOrganizer.mergeTimeline(
                    events: dayEvents,
                    reminders: dayReminders,
                    calendar: calendar,
                    today: now
                )
                if !merged.isEmpty {
                    if isGrouped {
                        classicGroupedTray {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(merged.enumerated()), id: \.element.id) { index, entry in
                                    if index > 0 {
                                        classicAgendaDivider
                                    }
                                    switch entry {
                                    case .event(let event):
                                        eventRow(event, inGroupedContainer: true)
                                    case .reminder(let reminder):
                                        reminderRow(reminder, inGroupedContainer: true)
                                    }
                                }
                            }
                        }
                    } else {
                        ForEach(merged) { entry in
                            switch entry {
                            case .event(let event):
                                eventRow(event)
                            case .reminder(let reminder):
                                reminderRow(reminder)
                            }
                        }
                    }
                }
            } else {
                if !dayEvents.isEmpty {
                    if isGrouped {
                        classicGroupedTray {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(dayEvents.enumerated()), id: \.element.id) { index, event in
                                    if index > 0 {
                                        classicAgendaDivider
                                    }
                                    eventRow(event, inGroupedContainer: true)
                                }
                            }
                        }
                    } else {
                        ForEach(dayEvents) { event in
                            eventRow(event)
                        }
                    }
                }

                if !dayReminders.isEmpty {
                    remindersSectionHeader(
                        title: L.t("Reminders"),
                        count: dayReminders.count,
                        isCollapsed: $isRemindersCollapsed
                    )
                    .padding(.top, dayEvents.isEmpty ? 0 : 4)

                    if !isRemindersCollapsed {
                        if isGrouped {
                            classicGroupedTray {
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(Array(dayReminders.enumerated()), id: \.element.id) { index, reminder in
                                        if index > 0 {
                                            classicAgendaDivider
                                        }
                                        reminderRow(reminder, inGroupedContainer: true)
                                    }
                                }
                            }
                        } else {
                            ForEach(dayReminders) { reminder in
                                reminderRow(reminder)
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
                .padding(.top, (dayEvents.isEmpty && dayReminders.isEmpty) ? 0 : 4)

                if !isUndatedCollapsed {
                    if isGrouped {
                        classicGroupedTray {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(undated.enumerated()), id: \.element.id) { index, reminder in
                                    if index > 0 {
                                        classicAgendaDivider
                                    }
                                    reminderRow(reminder, inGroupedContainer: true)
                                }
                            }
                        }
                    } else {
                        ForEach(undated) { reminder in
                            reminderRow(reminder)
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
                        .foregroundStyle(Design.popoverAuxiliaryText)
                        .frame(width: 10)
                    Text(title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Design.popoverSecondaryText)
                    if count > 0 {
                        Text("\(count)")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Design.popoverSecondaryText)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Design.popoverCardFill, in: Capsule())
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

    private func reminderRow(_ item: ReminderItem, inGroupedContainer: Bool = false) -> some View {
        let isExpanded = expandedReminderID == item.id
        let visuallyCompleted = reminderStore.isVisuallyCompleted(item)
        let isPendingHide = reminderStore.pendingCompletionIDs.contains(item.id)
        let isPastDay = !visuallyCompleted && ReminderOrganizer.isPastDueDay(item, today: now, calendar: calendar)
        let isOverdue = !visuallyCompleted && ReminderOrganizer.isOverdue(item, now: now, calendar: calendar)
        let accent = Design.readableEventColor(item.listColor)

        return VStack(alignment: .leading, spacing: 5) {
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
                        .foregroundStyle(visuallyCompleted ? Design.popoverSecondaryText : Color.primary)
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
                                .foregroundStyle(isOverdue ? Design.festivalRed : (visuallyCompleted ? Design.popoverAuxiliaryText : Design.popoverSecondaryText))
                            Text("· \(item.listTitle)")
                                .font(.system(size: 10))
                                .foregroundStyle(Design.popoverAuxiliaryText)
                                .lineLimit(1)
                        } else if item.dueDate != nil {
                            Text(L.t("All-day"))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(visuallyCompleted ? Design.popoverAuxiliaryText : Design.popoverSecondaryText)
                            Text("· \(item.listTitle)")
                                .font(.system(size: 10))
                                .foregroundStyle(Design.popoverAuxiliaryText)
                                .lineLimit(1)
                        } else {
                            Text(item.listTitle)
                                .font(.system(size: 10))
                                .foregroundStyle(Design.popoverAuxiliaryText)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)

                if isPendingHide {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            reminderStore.toggleCompletion(item)
                        }
                    } label: {
                        Text(L.t("Undo"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .withoutFocusRing()
                } else if let badge = item.priority.badgeText, !visuallyCompleted {
                    Text(badge)
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(item.priority == .high ? Design.festivalRed : Design.workdayOrange)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.16)) {
                    expandedReminderID = isExpanded ? nil : item.id
                }
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 5) {
                    Label(item.listTitle, systemImage: "checklist")
                        .font(.system(size: 10))
                        .foregroundStyle(Design.popoverSecondaryText)
                        .lineLimit(1)

                    if let notes = item.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                        Text(notes)
                            .font(.system(size: 10))
                            .foregroundStyle(Design.popoverSecondaryText)
                            .lineLimit(3)
                            .padding(5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4.5))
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
                        }

                        if !item.isSample {
                            Button {
                                reminderStore.openReminderInRemindersApp(item)
                                onClosePopover()
                            } label: {
                                Label(L.t("Open in Reminders"), systemImage: "arrow.up.forward.app")
                                    .font(.system(size: 10))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }
                }
                .padding(.leading, 27)
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, inGroupedContainer ? 8.5 : 7.5)
        .padding(.vertical, inGroupedContainer ? 6.5 : 6)
        .opacity(visuallyCompleted ? 0.62 : 1)
        .background(
            Group {
                if inGroupedContainer {
                    isExpanded ? Design.popoverCardHoverFill : Color.clear
                } else {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isExpanded ? Design.popoverCardHoverFill : Design.popoverCardFill)
                }
            }
        )
        .overlay(
            Group {
                if !inGroupedContainer {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Design.popoverCardStroke, lineWidth: 1)
                }
            }
        )
    }

    private var remindersConnectBar: some View {
        let isDenied = reminderStore.authState == .denied || reminderStore.authState == .restricted
        return HStack(spacing: 7) {
            Image(systemName: "checklist")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isDenied ? Color.orange : Color(hex: 0xF59E0B))

            Text(isDenied ? L.t("Reminders Access Denied") : L.t("Connect Apple Reminders"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Design.popoverSecondaryText)
                .lineLimit(1)

            Spacer(minLength: 4)

            if isDenied {
                Button(L.t("Settings")) {
                    reminderStore.openRemindersPrivacySettings()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            } else {
                Button(L.t("Allow")) {
                    reminderStore.requestAccess()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
            }

            Button {
                settings.showRemindersInPopover = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(Design.popoverAuxiliaryText)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .withoutFocusRing()
            .help(L.t("Dismiss"))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(Design.popoverCardFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Design.popoverCardStroke, lineWidth: 1)
        )
    }

    private func formattedReminderTime(_ date: Date) -> String {
        let f = PopoverFormatCache.timeFormatter(locale: locale, calendar: calendar, use24h: settings.use24HourClock, timeZone: .current)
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
            // Single-click view switch: All Calendars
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

            // Native submenu for fine-grained individual calendar toggling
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
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(isGroupFiltered ? Color.accentColor : Color.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
                (isGroupFiltered ? Color.accentColor.opacity(0.12) : Design.popoverCardFill),
                in: Capsule()
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L.t("Filter Calendars"))
    }

    // MARK: - Permission Card & Event Row

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: store.authState == .denied ? "calendar.badge.exclamationmark" : "calendar.badge.plus")
                    .font(.system(size: 16))
                    .foregroundStyle(store.authState == .denied ? .orange : .accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.authState == .denied ? L.t("Calendar Access Denied") : L.t("Calendar Access Needed"))
                        .font(.system(size: 12, weight: .semibold))
                    Text(
                        store.authState == .denied
                            ? L.t("Enable Kalo in System Settings › Privacy & Security › Calendars.")
                            : L.t("Grant access so Kalo can show your daily events and one-click meeting join buttons.")
                    )
                    .font(.system(size: 10.5))
                    .foregroundStyle(Design.popoverSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 6) {
                if store.authState == .denied || store.authState == .restricted {
                    Button(L.t("Open System Settings")) {
                        store.openCalendarPrivacySettings()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                } else {
                    Button(L.t("Grant Calendar Access")) {
                        store.requestAccess()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                Button(L.t("Preview with Sample Events")) {
                    settings.useSampleEvents = true
                    store.reloadAll()
                    reminderStore.reloadAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Design.popoverCardFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Design.popoverCardStroke, lineWidth: 1)
        )
    }

    private func eventRow(_ event: CalendarEventItem, inGroupedContainer: Bool = false) -> some View {
        let isExpanded = expandedEventID == event.id
        let isNow = event.isHappeningNow(at: now)
        let isPast =
            calendar.isDate(store.selectedDate, inSameDayAs: now)
            && !event.isAllDay
            && event.endDate <= now

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 7) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Design.readableEventColor(event.calendarColor))
                    .frame(width: 3, height: 28)
                    .opacity(isPast ? 0.55 : 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                        .font(.system(size: 12, weight: .medium))
                        .strikethrough(event.isDeclined, color: .secondary)
                        .foregroundStyle(isPast ? Design.popoverSecondaryText : Color.primary)
                        .lineLimit(isExpanded ? 3 : 1)

                    HStack(spacing: 5) {
                        Text(timeRangeText(for: event))
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(isPast ? Design.popoverAuxiliaryText : Design.popoverSecondaryText)

                        if isNow {
                            Text(L.t("Now"))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 0.5)
                                .background(Design.liveActionGreen, in: Capsule())
                        } else if !event.isAllDay && !isPast && calendar.isDateInToday(event.startDate) {
                            let rel = relativeTimeLabel(for: event)
                            if !rel.isEmpty {
                                Text(rel)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                }

                Spacer(minLength: 4)

                if let link = event.meetingLink {
                    Button {
                        joinMeeting(link.url)
                    } label: {
                        Label(L.t(link.provider.shortJoinTitleKey), systemImage: link.provider.symbolName)
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                    .tint(isNow ? Design.liveActionGreen : Color.accentColor)
                    .help(link.url.absoluteString)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.16)) {
                    expandedEventID = isExpanded ? nil : event.id
                }
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Label(event.calendarTitle, systemImage: "calendar")
                            .font(.system(size: 10))
                            .foregroundStyle(Design.popoverSecondaryText)
                            .lineLimit(1)

                        if event.attendeeCount > 0 {
                            Label(L.f("%d attendees", event.attendeeCount), systemImage: "person.2")
                                .font(.system(size: 10))
                                .foregroundStyle(Design.popoverSecondaryText)
                        }
                    }

                    if let loc = event.location?.trimmingCharacters(in: .whitespacesAndNewlines), !loc.isEmpty {
                        Label(loc, systemImage: "mappin.and.ellipse")
                            .font(.system(size: 10))
                            .foregroundStyle(Design.popoverSecondaryText)
                            .lineLimit(2)
                    }

                    if let notes = event.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                        Text(notes)
                            .font(.system(size: 10))
                            .foregroundStyle(Design.popoverSecondaryText)
                            .lineLimit(3)
                            .padding(5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4.5))
                    }

                    HStack(spacing: 6) {
                        if let link = event.meetingLink {
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(link.url.absoluteString, forType: .string)
                                copiedEventID = event.id
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                    if copiedEventID == event.id { copiedEventID = nil }
                                }
                            } label: {
                                Label(
                                    copiedEventID == event.id ? L.t("Link Copied") : L.t("Copy Meeting Link"),
                                    systemImage: copiedEventID == event.id ? "checkmark" : "doc.on.doc"
                                )
                                .font(.system(size: 10))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }

                        if !event.isSample {
                            Button {
                                store.openEventInCalendarApp(event)
                                onClosePopover()
                            } label: {
                                Label(L.t("Open in Calendar"), systemImage: "arrow.up.forward.app")
                                    .font(.system(size: 10))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }
                }
                .padding(.leading, 10)
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, inGroupedContainer ? 8.5 : 7.5)
        .padding(.vertical, inGroupedContainer ? 6.5 : 6)
        .background(
            Group {
                if inGroupedContainer {
                    isNow
                        ? Design.liveActionGreen.opacity(0.10)
                        : (isExpanded ? Design.popoverCardHoverFill : Color.clear)
                } else {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isNow ? Design.liveActionGreen.opacity(0.10) : (isExpanded ? Design.popoverCardHoverFill : Design.popoverCardFill))
                }
            }
        )
        .overlay(
            Group {
                if !inGroupedContainer {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Design.popoverCardStroke, lineWidth: 1)
                }
            }
        )
    }

    // MARK: - Vertical World Clocks (1 Time Zone per Row)

    @ViewBuilder
    private var worldClocksSection: some View {
        let rowsContent = VStack(spacing: 0) {
            ForEach(Array(settings.worldClocks.enumerated()), id: \.element.id) { idx, clock in
                if idx > 0 {
                    Rectangle()
                        .fill(Design.popoverHairline)
                        .frame(height: 0.5)
                        .padding(.leading, 30)
                }
                worldClockRow(clock)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)

        if settings.worldClocks.count > 4 {
            ScrollView(.vertical, showsIndicators: false) {
                rowsContent
                    .background(ScrollViewScrollerHider())
            }
            .scrollIndicators(.never)
            .frame(height: 116)
        } else {
            rowsContent
        }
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
                .font(.system(size: 10))
                .foregroundStyle(isDaytime ? Design.clockDaySun : Design.clockNightMoon)
                .frame(width: 14, alignment: .center)

            Text(clock.displayName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.9))
                .lineLimit(1)
                .layoutPriority(2)

            if let cityHoliday {
                Text(cityHoliday.shortName)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(Design.festivalRed)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Design.festivalRed.opacity(0.12), in: Capsule())
                    .help(cityHoliday.name)
            }

            Spacer(minLength: 4)

            Text(worldClockMetaLabel(for: tz))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Design.popoverAuxiliaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)

            Text(formattedTime(in: tz))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(minWidth: settings.use24HourClock ? 40 : 58, alignment: .trailing)
        }
        .frame(height: 26)
    }

    // MARK: - Software Update Strip

    @ViewBuilder
    private var updateBannerSection: some View {
        switch updater.state {
        case .available(let info):
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L.t("Update Available"))
                        .font(.system(size: 11, weight: .semibold))
                    Text("v\(info.version)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Design.popoverSecondaryText)
                }
                Spacer(minLength: 4)
                Button {
                    onClosePopover()
                    UpdateWindowController.shared.show(info)
                } label: {
                    Text(L.t("Update"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Design.accentForeground)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                }
                .buttonStyle(.plain)
                .withoutFocusRing()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.accentColor.opacity(0.08))

        case .downloading(let info, let progress):
            Button {
                onClosePopover()
                UpdateWindowController.shared.show(info)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(L.f("Downloading v%@…", info.version))
                            .font(.system(size: 10.5, weight: .medium))
                        Spacer()
                        Text("\(Int(progress * 100))%")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Design.popoverSecondaryText)
                    }
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .withoutFocusRing()

        case .verifying(let info):
            Button {
                onClosePopover()
                UpdateWindowController.shared.show(info)
            } label: {
                HStack(spacing: 7) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L.f("Verifying v%@…", info.version))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Design.popoverSecondaryText)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .withoutFocusRing()

        case .installing(let info):
            Button {
                onClosePopover()
                UpdateWindowController.shared.show(info)
            } label: {
                HStack(spacing: 7) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L.f("Installing v%@…", info.version))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Design.popoverSecondaryText)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .withoutFocusRing()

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
        HolidayFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
            ForEach(holidays) { item in
                let tint = holidayPillTint(for: item)
                HStack(spacing: 3.5) {
                    Text(item.flagPrefix)
                        .font(.system(size: 9.5))
                    Text(item.name)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                    if item.isOffDayInPrimary && item.category != .adjustedWorkday {
                        Text(L.t("Off", language: settings.uiLanguage))
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(tint.opacity(0.85))
                            .padding(.horizontal, 3.5)
                            .padding(.vertical, 0.5)
                            .background(tint.opacity(0.14), in: Capsule())
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(tint.opacity(0.11), in: Capsule())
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
        let info = CalendarAnnotations.annotation(for: date, calendar: calendar, options: annotationOptions)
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
        let f = PopoverFormatCache.timeFormatter(locale: locale, calendar: calendar, use24h: settings.use24HourClock, timeZone: tz)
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

@MainActor
enum PopoverFormatCache {
    private static var monthFormatters: [String: DateFormatter] = [:]
    private static var headingFormatters: [String: DateFormatter] = [:]
    private static var shortDateFormatters: [String: DateFormatter] = [:]
    private static var weekdayFormatters: [String: DateFormatter] = [:]
    private static var timeFormatters: [String: DateFormatter] = [:]
    private static var numericMonthDayFormatters: [String: DateFormatter] = [:]

    static func monthTitle(for date: Date, locale: Locale, calendar: Calendar) -> String {
        let key = locale.identifier
        let f: DateFormatter
        if let cached = monthFormatters[key] {
            f = cached
        } else {
            let nf = DateFormatter()
            nf.locale = locale
            nf.setLocalizedDateFormatFromTemplate("yMMMM")
            monthFormatters[key] = nf
            f = nf
        }
        f.calendar = calendar
        return f.string(from: date)
    }

    static func dayHeading(for date: Date, locale: Locale, calendar: Calendar) -> String {
        let key = locale.identifier
        let f: DateFormatter
        if let cached = headingFormatters[key] {
            f = cached
        } else {
            let nf = DateFormatter()
            nf.locale = locale
            nf.setLocalizedDateFormatFromTemplate("EEEMMMd")
            headingFormatters[key] = nf
            f = nf
        }
        f.calendar = calendar
        return f.string(from: date)
    }

    static func weekdayName(for date: Date, locale: Locale, calendar: Calendar) -> String {
        let key = locale.identifier
        let f: DateFormatter
        if let cached = weekdayFormatters[key] {
            f = cached
        } else {
            let nf = DateFormatter()
            nf.locale = locale
            nf.setLocalizedDateFormatFromTemplate("EEEE")
            weekdayFormatters[key] = nf
            f = nf
        }
        f.calendar = calendar
        return f.string(from: date)
    }

    static func shortDate(for date: Date, locale: Locale, calendar: Calendar) -> String {
        let key = locale.identifier
        let f: DateFormatter
        if let cached = shortDateFormatters[key] {
            f = cached
        } else {
            let nf = DateFormatter()
            nf.locale = locale
            nf.setLocalizedDateFormatFromTemplate("MMMd")
            shortDateFormatters[key] = nf
            f = nf
        }
        f.calendar = calendar
        return f.string(from: date)
    }

    static func timeFormatter(locale: Locale, calendar: Calendar, use24h: Bool, timeZone: TimeZone) -> DateFormatter {
        let key = "\(locale.identifier)|\(use24h)|\(timeZone.identifier)"
        if let cached = timeFormatters[key] {
            cached.calendar = calendar
            return cached
        }
        let f = DateFormatter()
        f.locale = locale
        f.calendar = calendar
        f.timeZone = timeZone
        f.dateFormat = use24h ? "HH:mm" : "h:mm a"
        timeFormatters[key] = f
        return f
    }

    static func numericMonthDayFormatter(calendar: Calendar, timeZone: TimeZone) -> DateFormatter {
        let key = "\(calendar.identifier)|\(timeZone.identifier)"
        if let cached = numericMonthDayFormatters[key] {
            cached.calendar = calendar
            return cached
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = timeZone
        f.dateFormat = "M/d"
        numericMonthDayFormatters[key] = f
        return f
    }

    static func eventTimeRange(
        for event: CalendarEventItem,
        locale: Locale,
        calendar: Calendar,
        use24h: Bool,
        timeZone: TimeZone = .current
    ) -> String {
        if event.isAllDay {
            return L.t("All-day")
        }
        var displayCal = calendar
        displayCal.timeZone = timeZone
        let tf = timeFormatter(locale: locale, calendar: displayCal, use24h: use24h, timeZone: timeZone)
        let startTime = tf.string(from: event.startDate)
        let endTime = tf.string(from: event.endDate)
        if displayCal.isDate(event.startDate, inSameDayAs: event.endDate) {
            return "\(startTime) – \(endTime)"
        }
        let df = numericMonthDayFormatter(calendar: displayCal, timeZone: timeZone)
        return "\(df.string(from: event.startDate)) \(startTime) – \(df.string(from: event.endDate)) \(endTime)"
    }
}

/// Compact left-aligned wrapping flow layout used for the selected-day multi-country holiday strip.
struct HolidayFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 5
    var verticalSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            usedWidth = max(usedWidth, x + size.width)
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(usedWidth, maxWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
