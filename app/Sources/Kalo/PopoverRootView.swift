import Combine
import SwiftUI

/// Root popover view that dispatches between the classic and soft visual styles.
struct PopoverView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var store: CalendarStore
    @ObservedObject var reminderStore: ReminderStore
    let onOpenSettings: () -> Void
    let onClosePopover: () -> Void
    let onQuit: () -> Void
    var fixedNow: Date? = nil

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
    }

    var body: some View {
        if settings.popoverStyle == .soft {
            SoftPopoverView(
                settings: settings,
                store: store,
                reminderStore: reminderStore,
                onOpenSettings: onOpenSettings,
                onClosePopover: onClosePopover,
                onQuit: onQuit,
                fixedNow: fixedNow
            )
        } else {
            ClassicPopoverView(
                settings: settings,
                store: store,
                reminderStore: reminderStore,
                onOpenSettings: onOpenSettings,
                onClosePopover: onClosePopover,
                onQuit: onQuit,
                fixedNow: fixedNow
            )
        }
    }
}
