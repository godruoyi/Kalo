import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    func show() {
        if window == nil {
            let size = NSSize(width: Design.settingsWidth, height: Design.settingsHeight)
            let w = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            w.title = L.t("Kalo Settings")
            // Transparent titlebar with hidden title so the frosted sidebar flows seamlessly into the content header.
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.appearance = Settings.shared.appearance.nsAppearance
            w.contentMinSize = size
            w.contentMaxSize = size
            w.center()
            let hosting = NSHostingView(
                rootView: SettingsView(
                    settings: Settings.shared,
                    store: CalendarStore.shared,
                    reminderStore: ReminderStore.shared
                )
                    .ignoresSafeArea()
            )
            hosting.frame = NSRect(origin: .zero, size: size)
            hosting.autoresizingMask = [.width, .height]
            w.contentView = hosting
            w.delegate = self
            window = w
        } else {
            window?.title = L.t("Kalo Settings")
            window?.appearance = Settings.shared.appearance.nsAppearance
        }

        // Always remain a pure menu bar app (.accessory) without showing a Dock icon.
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showGeneralTab() {
        show()
        NotificationCenter.default.post(name: .kaloSelectGeneralSettingsTab, object: nil)
    }

    func showRemindersTab() {
        show()
        NotificationCenter.default.post(name: .kaloSelectRemindersSettingsTab, object: nil)
    }

    func applyAppearance(_ appearance: NSAppearance?) {
        window?.appearance = appearance
    }

    func windowWillClose(_ notification: Notification) {}
}

extension Notification.Name {
    static let kaloSelectGeneralSettingsTab = Notification.Name("KaloSelectGeneralSettingsTab")
    static let kaloSelectRemindersSettingsTab = Notification.Name("KaloSelectRemindersSettingsTab")
}
