import AppKit
import Combine
import SwiftUI

/// Rounded popover body without a menu bar arrow.
///
/// System menu bar extras such as Wi-Fi and Control Center hang a plain rounded panel below the
/// menu bar. `NSPopover` draws its arrow with a system vibrancy material that never matches
/// Kalo's near-opaque background and also competes with the status item context menu, so we
/// draw the chrome ourselves without an arrow.
struct PopoverChromeShape: Shape {
    var cornerRadius: CGFloat = 12

    func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect)
    }
}

/// Wraps the popover content in the custom chrome and reserves transparent margin for the shadow.
struct PopoverChromeView<Content: View>: View {
    @ObservedObject var settings: Settings
    let cornerRadius: CGFloat
    let shadowPadding: CGFloat
    let content: Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isSoft = settings.popoverStyle == .soft
        let isDark = colorScheme == .dark
        let radius = isSoft ? SoftDesign.cornerRadius : cornerRadius
        ZStack(alignment: .top) {
            if isSoft {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(SoftDesign.chromeGradient(isDark: isDark))
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(SoftDesign.chromeBorderGradient(isDark: isDark), lineWidth: 0.75)
                    )
                    // Tight downward drop shadow strictly within shadowPadding so no gray band
                    // appears on the left or right edges when opened from the menu bar.
                    .shadow(
                        color: Color.black.opacity(isDark ? 0.38 : 0.15),
                        radius: 7,
                        x: 0,
                        y: 4
                    )
            } else {
                PopoverChromeShape(cornerRadius: radius)
                    .fill(Design.popoverBackground)
                    .overlay(
                        PopoverChromeShape(cornerRadius: radius)
                            .stroke(Design.popoverHairline, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.22), radius: 10, x: 0, y: 4)
            }

            content
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(shadowPadding)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Hosting controller that reports SwiftUI's preferred content size whenever layout changes.
///
/// `NSHostingController` with `.preferredContentSize` keeps `preferredContentSize` in sync with
/// SwiftUI content, but does not emit KVO or preference updates for it. Overriding `viewDidLayout`
/// gives the panel a reliable signal to follow content height changes (date switching, event
/// list, update banner).
@MainActor
final class PopoverHostingController<Content: View>: NSHostingController<Content> {
    var onPreferredSizeChange: (@MainActor (CGSize) -> Void)?

    private var lastReportedSize: CGSize = .zero
    private var pendingSize: CGSize = .zero
    private var isReportScheduled = false

    override func viewDidLayout() {
        super.viewDidLayout()
        let size = preferredContentSize
        guard size.width > 0, size.height > 0,
              abs(size.width - lastReportedSize.width) > 0.5
                || abs(size.height - lastReportedSize.height) > 0.5
        else { return }
        lastReportedSize = size
        pendingSize = size
        guard !isReportScheduled else { return }
        isReportScheduled = true
        // Never mutate NSWindow.frame re-entrantly inside viewDidLayout(); coalesce and apply
        // right after the current layout pass using the stored menu-bar top anchor.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isReportScheduled = false
            self.onPreferredSizeChange?(self.pendingSize)
        }
    }
}

/// Shared geometry for the custom popover chrome.
enum PopoverChromeMetrics {
    static let cornerRadius: CGFloat = 12
    static let shadowPadding: CGFloat = 18
    /// Gap between the bottom of the menu bar and the top of the panel, matching system menus.
    static let menuBarGap: CGFloat = 5
    static let screenMargin: CGFloat = 8

    static func panelHeight(contentHeight: CGFloat) -> CGFloat {
        contentHeight + shadowPadding * 2
    }

    /// Horizontal origin of the panel body. Like system menu bar menus, the panel's trailing edge
    /// aligns with the status item's trailing edge and shifts left as needed to stay on screen.
    static func bodyMinX(
        anchorMaxX: CGFloat,
        bodyWidth: CGFloat,
        visibleFrame: CGRect,
        margin: CGFloat = screenMargin
    ) -> CGFloat {
        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - margin - bodyWidth)
        let preferred = anchorMaxX - bodyWidth
        return min(max(preferred, minX), maxX)
    }

    /// Resizes a panel to fit new content while keeping its top edge anchored under the menu bar.
    static func resizedFrame(current: NSRect, contentHeight: CGFloat) -> NSRect {
        let height = panelHeight(contentHeight: contentHeight)
        return NSRect(
            x: current.minX,
            y: current.maxY - height,
            width: current.width,
            height: height
        )
    }
}

/// Decides what a status item click should do for the calendar panel.
///
/// Clicking the status item can auto-close the panel earlier in the same mouseDown (the app
/// resigns active), before the button action runs. The close timestamp guard makes that click
/// count as a dismissal instead of immediately reopening the panel.
enum PopoverTogglePolicy {
    static let autoCloseGuard: TimeInterval = 0.25

    enum Action: Equatable {
        case open
        case close
        case ignore
    }

    static func action(
        isShown: Bool,
        secondsSinceClose: TimeInterval,
        guardInterval: TimeInterval = autoCloseGuard
    ) -> Action {
        if isShown { return .close }
        if secondsSinceClose < guardInterval { return .ignore }
        return .open
    }
}

/// Borderless panel that can become key while Kalo stays an accessory app.
@MainActor
final class PopoverPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        // Below popUpMenu so status item context menus always draw above the panel.
        level = .statusBar
        hidesOnDeactivate = false
        isMovable = false
        isMovableByWindowBackground = false
        animationBehavior = .none
        collectionBehavior = [.moveToActiveSpace, .transient, .ignoresCycle, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
    }
}

/// Owns the calendar panel and positions it under the status item like a system menu bar menu.
@MainActor
final class PopoverPanelController {
    private let panel: PopoverPanel
    private let hostingController: PopoverHostingController<PopoverChromeView<AnyView>>
    private var escapeMonitor: Any?
    /// Exact menu-bar-anchored origin recorded on `show(relativeTo:)` so height changes
    /// (e.g. Week/Month toggle) always keep the top edge locked at the same screen Y.
    private var anchoredTopY: CGFloat?
    private var anchoredMinX: CGFloat?

    /// Invoked when the panel asks to close (e.g. Escape pressed).
    var onRequestClose: (() -> Void)?

    var isShown: Bool { panel.isVisible }

    init<Content: View>(@ViewBuilder content: () -> Content) {
        panel = PopoverPanel()
        hostingController = PopoverHostingController(
            rootView: PopoverChromeView(
                settings: Settings.shared,
                cornerRadius: PopoverChromeMetrics.cornerRadius,
                shadowPadding: PopoverChromeMetrics.shadowPadding,
                content: AnyView(content())
            )
        )
        hostingController.sizingOptions = .preferredContentSize
        panel.contentViewController = hostingController
        hostingController.onPreferredSizeChange = { [weak self] size in
            self?.resizePanel(preferredSize: size)
        }
    }

    func applyAppearance(_ appearance: NSAppearance?) {
        panel.appearance = appearance
        hostingController.view.appearance = appearance
    }

    func show(relativeTo button: NSStatusBarButton, appearance: NSAppearance?) {
        applyAppearance(appearance)

        hostingController.view.layoutSubtreeIfNeeded()
        var ideal = hostingController.preferredContentSize
        if ideal.width <= 0 || ideal.height <= 0 {
            ideal = hostingController.view.fittingSize
        }
        let bodyWidth = Design.popoverWidth
        let chromeHeight = PopoverChromeMetrics.shadowPadding * 2
        let idealContentHeight = max(0, ideal.height - chromeHeight)
        let size = NSSize(
            width: max(ideal.width, bodyWidth + PopoverChromeMetrics.shadowPadding * 2),
            height: PopoverChromeMetrics.panelHeight(contentHeight: idealContentHeight)
        )

        guard let buttonWindow = button.window else { return }
        let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero

        // Trailing-align the panel with the status item like system menu bar menus; when the item
        // sits near the screen edge the panel shifts left and stays inside the visible frame.
        let bodyMinX = PopoverChromeMetrics.bodyMinX(
            anchorMaxX: anchor.maxX,
            bodyWidth: bodyWidth,
            visibleFrame: visible
        )
        let originX = (bodyMinX - PopoverChromeMetrics.shadowPadding).rounded()

        // Hang the panel just below the menu bar, like a system menu bar menu.
        let bodyTopY = anchor.minY - PopoverChromeMetrics.menuBarGap
        let topY = (bodyTopY + PopoverChromeMetrics.shadowPadding).rounded()
        let originY = topY - size.height

        anchoredMinX = originX
        anchoredTopY = topY

        panel.setFrame(
            NSRect(x: originX, y: originY, width: size.width, height: size.height),
            display: true
        )
        panel.makeKeyAndOrderFront(nil)
        installEscapeMonitor()
    }

    func hide() {
        removeEscapeMonitor()
        if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    /// Follows SwiftUI content height changes (Week/Month toggle, date switching, event list,
    /// update banner) while keeping the panel's top edge strictly locked under the menu bar.
    private func resizePanel(preferredSize: CGSize) {
        let chromeHeight = PopoverChromeMetrics.shadowPadding * 2
        let contentHeight = max(0, preferredSize.height - chromeHeight)
        guard panel.isVisible, contentHeight > 0 else { return }

        let targetHeight = PopoverChromeMetrics.panelHeight(contentHeight: contentHeight)
        let targetX = anchoredMinX ?? panel.frame.minX
        let targetTopY = anchoredTopY ?? panel.frame.maxY
        let newFrame = NSRect(
            x: targetX,
            y: targetTopY - targetHeight,
            width: panel.frame.width,
            height: targetHeight
        )
        guard abs(panel.frame.height - newFrame.height) > 0.5
                || abs(panel.frame.minY - newFrame.minY) > 0.5
                || abs(panel.frame.maxY - newFrame.maxY) > 0.5
        else { return }
        panel.setFrame(newFrame, display: true)
    }

    private func installEscapeMonitor() {
        removeEscapeMonitor()
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }
            self?.onRequestClose?()
            return nil
        }
    }

    private func removeEscapeMonitor() {
        if let monitor = escapeMonitor {
            NSEvent.removeMonitor(monitor)
            escapeMonitor = nil
        }
    }
}
