import AppKit
import SwiftUI

/// Bundled guide screenshots live in `Resources/MeetingGuides` inside the app bundle.
enum MeetingGuideAssets {
    private static let directoryName = "MeetingGuides"

    static func url(named name: String) -> URL? {
        if let png = Bundle.main.url(
            forResource: name, withExtension: "png", subdirectory: directoryName)
        {
            return png
        }
        return Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: directoryName)
    }

    static func image(named name: String) -> NSImage? {
        guard let url = url(named: name) else { return nil }
        return NSImage(contentsOf: url)
    }

    static func openInPreview(named name: String) {
        guard let url = url(named: name) else { return }
        NSWorkspace.shared.open(url)
    }
}

/// Meeting platforms that can be connected by syncing their calendar into macOS Calendar.
enum MeetingIntegrationProvider: String, CaseIterable, Identifiable {
    case tencentMeeting
    case feishu
    case googleMeet

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .tencentMeeting: return "Tencent Meeting"
        case .feishu: return "Feishu"
        case .googleMeet: return "Google Meet"
        }
    }

    var accentColor: Color {
        switch self {
        case .tencentMeeting: return Color(hex: 0x1E6FFF)
        case .feishu: return Color(hex: 0x3370FF)
        case .googleMeet: return Color(hex: 0x1A73E8)
        }
    }

    var symbolName: String { "video.fill" }

    var logoResourceName: String {
        switch self {
        case .tencentMeeting: return "provider-tencent"
        case .feishu: return "provider-feishu"
        case .googleMeet: return "provider-google-meet"
        }
    }
}

/// Displays the brand logo for a meeting platform (falls back to a system glyph).
struct ProviderLogo: View {
    let provider: MeetingIntegrationProvider
    var size: CGFloat = 21

    var body: some View {
        if let image = MeetingGuideAssets.image(named: provider.logoResourceName) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(provider.accentColor)
                Image(systemName: provider.symbolName)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
        }
    }
}

/// Prominent dropdown in the page header for switching the active meeting platform.
struct MeetingProviderPicker: View {
    @Binding var selection: MeetingIntegrationProvider
    @State private var isHovered = false
    @State private var presenter = MeetingProviderMenuPresenter()

    var body: some View {
        Button {
            presenter.show(selected: selection) { provider in
                selection = provider
            }
        } label: {
            HStack(spacing: 8) {
                ProviderLogo(provider: selection, size: 21)

                Text(L.t(selection.titleKey))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)

                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovered ? Color.primary.opacity(0.06) : Design.settingsSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isHovered ? Color.accentColor.opacity(0.55) : Design.settingsCardStroke,
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.10), radius: 2, y: 1)
            .contentShape(Rectangle())
            .background(MeetingProviderMenuAnchor(presenter: presenter))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(L.t("Switch meeting platform"))
    }
}

/// Presents a native NSMenu on click so the dropdown opens instantly and can show brand logos.
private final class MeetingProviderMenuPresenter: NSObject {
    weak var hostView: NSView?
    private var onSelect: ((MeetingIntegrationProvider) -> Void)?

    func show(
        selected: MeetingIntegrationProvider,
        onSelect: @escaping (MeetingIntegrationProvider) -> Void
    ) {
        guard let hostView else { return }
        self.onSelect = onSelect

        let menu = NSMenu()
        menu.autoenablesItems = false
        for provider in MeetingIntegrationProvider.allCases {
            let item = NSMenuItem(
                title: L.t(provider.titleKey),
                action: #selector(handleSelect(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = provider.rawValue
            item.state = provider == selected ? .on : .off
            if let logo = MeetingGuideAssets.image(named: provider.logoResourceName) {
                item.image = Self.menuIcon(from: logo, maxSide: 16)
            }
            menu.addItem(item)
        }

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -2), in: hostView)
    }

    @objc private func handleSelect(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
            let provider = MeetingIntegrationProvider(rawValue: raw)
        else {
            return
        }
        onSelect?(provider)
    }

    private static func menuIcon(from image: NSImage, maxSide: CGFloat) -> NSImage {
        let source =
            image.size.width > 0 && image.size.height > 0
            ? image.size
            : NSSize(width: maxSide, height: maxSide)
        let scale = min(maxSide / source.width, maxSide / source.height)
        let target = NSSize(width: source.width * scale, height: source.height * scale)
        let icon = NSImage(size: target)
        icon.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(
            in: NSRect(origin: .zero, size: target),
            from: .zero,
            operation: .sourceOver,
            fraction: 1
        )
        icon.unlockFocus()
        return icon
    }
}

private struct MeetingProviderMenuAnchor: NSViewRepresentable {
    let presenter: MeetingProviderMenuPresenter

    func makeNSView(context: Context) -> NSView {
        let view = PassthroughAnchorView()
        presenter.hostView = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        presenter.hostView = nsView
    }
}

private final class PassthroughAnchorView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Guided, read-only onboarding for platforms that sync to macOS Calendar.
struct MeetingAccountsSettingsView: View {
    @ObservedObject var store: CalendarStore
    let provider: MeetingIntegrationProvider

    var body: some View {
        providerGuide
    }

    @ViewBuilder
    private var providerGuide: some View {
        switch provider {
        case .tencentMeeting:
            tencentMeetingGuide
        case .feishu:
            feishuGuide
        case .googleMeet:
            googleMeetGuide
        }
    }

    private var tencentMeetingGuide: some View {
        MeetingProviderGuide(
            steps: [
                MeetingGuideStep(
                    title: L.t("Get your sync account"),
                    detail: L.t(
                        "Open Tencent Meeting, click Settings at the bottom-left → General → Sync Calendar. Under “Sync to other calendars via account”, copy the account/username and server, then click Get Password."
                    ),
                    screenshots: [
                        MeetingGuideScreenshot(
                            resourceName: "tencent-account",
                            caption: L.t("Tencent Meeting: Settings → General → Sync Calendar")
                        )
                    ]
                ),
                MeetingGuideStep(
                    title: L.t("Add the account to macOS Calendar"),
                    detail: L.t(
                        "Open macOS System Settings → Internet Accounts → Add Account…, choose from a list, then select CalDAV Account. Set Account Type to Manual, enter the username, password, and server, then click Sign In."
                    ),
                    screenshots: [
                        MeetingGuideScreenshot(
                            resourceName: "macos-add-calendar-account-1",
                            caption: L.t("Add Account…")
                        ),
                        MeetingGuideScreenshot(
                            resourceName: "macos-add-calendar-account-2",
                            caption: L.t("Choose from a list")
                        ),
                        MeetingGuideScreenshot(
                            resourceName: "macos-add-calendar-account-4",
                            caption: L.t("Choose CalDAV Account")
                        ),
                    ],
                    action: .openInternetAccounts
                ),
                MeetingGuideStep(
                    title: L.t("Refresh calendars in Kalo"),
                    action: .refreshCalendars
                ),
            ],
            footnote: L.t(
                "The password must be requested again each time you use it. If syncing stops, generate a new password and update it in macOS Calendar."
            ),
            docURL: URL(string: "https://meeting.tencent.com/support/topic/1534/index.html")!,
            docLinkTitle: L.t("Official Guide"),
            onRefresh: { store.reloadAll() },
            onOpenInternetAccounts: { openInternetAccounts() }
        )
    }

    private var feishuGuide: some View {
        MeetingProviderGuide(
            steps: [
                MeetingGuideStep(
                    title: L.t("Open CalDAV sync settings"),
                    detail: L.t(
                        "In the Feishu desktop app, click your avatar → Settings → Calendar → CalDAV Sync → Open Settings."
                    ),
                    screenshots: [
                        MeetingGuideScreenshot(
                            resourceName: "feishu-caldav-entry",
                            caption: L.t("Feishu: Settings → Calendar → CalDAV Sync")
                        )
                    ]
                ),
                MeetingGuideStep(
                    title: L.t("Generate a CalDAV password"),
                    detail: L.t(
                        "Choose the device to sync, click Generate, then copy the username, password, and server address (usually caldav.feishu.cn). The password is shown only once."
                    ),
                    screenshots: [
                        MeetingGuideScreenshot(
                            resourceName: "feishu-caldav-config",
                            caption: L.t("Feishu: generated CalDAV account details")
                        )
                    ]
                ),
                MeetingGuideStep(
                    title: L.t("Add the account to macOS Calendar"),
                    detail: L.t(
                        "Open macOS System Settings → Internet Accounts → Add Account…, choose from a list, then select CalDAV Account. Set Account Type to Manual, enter the username, password, and server, then click Sign In."
                    ),
                    screenshots: [
                        MeetingGuideScreenshot(
                            resourceName: "macos-add-calendar-account-1",
                            caption: L.t("Add Account…")
                        ),
                        MeetingGuideScreenshot(
                            resourceName: "macos-add-calendar-account-2",
                            caption: L.t("Choose from a list")
                        ),
                        MeetingGuideScreenshot(
                            resourceName: "macos-add-calendar-account-4",
                            caption: L.t("Choose CalDAV Account")
                        ),
                    ],
                    action: .openInternetAccounts
                ),
                MeetingGuideStep(
                    title: L.t("Refresh calendars in Kalo"),
                    action: .refreshCalendars
                ),
            ],
            footnote: L.t(
                "Feishu CalDAV passwords are shown only once. If you lose it, generate a new password in Feishu."
            ),
            docURL: URL(string: "https://www.feishu.cn/hc/zh-CN/articles/360043178673")!,
            docLinkTitle: L.t("Official Guide"),
            onRefresh: { store.reloadAll() },
            onOpenInternetAccounts: { openInternetAccounts() }
        )
    }

    private var googleMeetGuide: some View {
        MeetingProviderGuide(
            steps: [
                MeetingGuideStep(
                    title: L.t("Add your Google account to macOS Calendar"),
                    detail: L.t(
                        "Open macOS System Settings → Internet Accounts → Add Account… → choose from a list → Google, then sign in with your Google account and allow Calendar access."
                    ),
                    screenshots: [
                        MeetingGuideScreenshot(
                            resourceName: "macos-add-calendar-account-1",
                            caption: L.t("Add Account…")
                        ),
                        MeetingGuideScreenshot(
                            resourceName: "macos-add-calendar-account-2",
                            caption: L.t("Choose from a list")
                        ),
                        MeetingGuideScreenshot(
                            resourceName: "macos-add-calendar-account-3",
                            caption: L.t("Choose Google")
                        ),
                    ],
                    action: .openInternetAccounts
                ),
                MeetingGuideStep(
                    title: L.t("Choose calendars to sync"),
                    detail: L.t(
                        "Select the calendars that contain your Google Meet meetings, then click Done."
                    )
                ),
                MeetingGuideStep(
                    title: L.t("Refresh calendars in Kalo"),
                    action: .refreshCalendars
                ),
            ],
            footnote: L.t(
                "Meetings with Google Meet links are recognized automatically and get a one-click Join button."
            ),
            docURL: URL(
                string:
                    "https://support.apple.com/zh-cn/guide/calendar/add-calendars-and-calendar-accounts-icl4308d6701/mac"
            )!,
            docLinkTitle: L.t("Official Guide"),
            onRefresh: { store.reloadAll() },
            onOpenInternetAccounts: { openInternetAccounts() }
        )
    }

    private func openInternetAccounts() {
        if let url = URL(
            string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension")
        {
            NSWorkspace.shared.open(url)
        }
    }
}

private enum MeetingGuideAction: Equatable {
    case openInternetAccounts
    case refreshCalendars
}

private struct MeetingGuideScreenshot: Identifiable {
    let id = UUID()
    let resourceName: String
    let caption: String
}

private struct MeetingGuideStep: Identifiable {
    let id = UUID()
    let title: String
    var detail: String = ""
    var screenshots: [MeetingGuideScreenshot] = []
    var action: MeetingGuideAction? = nil
}

private struct MeetingProviderGuide: View {
    let steps: [MeetingGuideStep]
    let footnote: String
    let docURL: URL
    let docLinkTitle: String
    let onRefresh: () -> Void
    let onOpenInternetAccounts: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if index > 0 {
                    Rectangle()
                        .fill(Design.settingsRowDivider)
                        .frame(height: 1)
                }
                stepView(number: index + 1, step: step)
            }

            if !footnote.isEmpty {
                Text(footnote)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func stepView(number: Int, step: MeetingGuideStep) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(number).")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(step.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                }

                Spacer(minLength: 12)

                if number == 1 {
                    Link(destination: docURL) {
                        Label(docLinkTitle, systemImage: "arrow.up.right.square")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }

                if let action = step.action {
                    actionButton(action)
                }
            }

            if !step.detail.isEmpty {
                Text(step.detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !step.screenshots.isEmpty {
                screenshotLayout(step.screenshots)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func actionButton(_ action: MeetingGuideAction) -> some View {
        switch action {
        case .openInternetAccounts:
            Button(L.t("Open Internet Accounts")) {
                onOpenInternetAccounts()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        case .refreshCalendars:
            Button(L.t("Refresh Calendars")) {
                onRefresh()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    @ViewBuilder
    private func screenshotLayout(_ screenshots: [MeetingGuideScreenshot]) -> some View {
        if screenshots.count == 1 {
            GuideScreenshot(screenshot: screenshots[0])
        } else {
            HStack(alignment: .top, spacing: 8) {
                ForEach(screenshots) { screenshot in
                    GuideScreenshot(screenshot: screenshot)
                        .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        }
    }
}

private struct GuideScreenshot: View {
    let screenshot: MeetingGuideScreenshot

    var body: some View {
        if let image = MeetingGuideAssets.image(named: screenshot.resourceName) {
            Button {
                MeetingGuideAssets.openInPreview(named: screenshot.resourceName)
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)
                    if !screenshot.caption.isEmpty {
                        Text(screenshot.caption)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L.t("Click to view full size"))
        }
    }
}
