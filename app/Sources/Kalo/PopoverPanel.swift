import AppKit
import Combine
import SwiftUI

/// Observable arrow position shared between the panel controller and the SwiftUI chrome.
@MainActor
final class PopoverChromeModel: ObservableObject {
    /// Horizontal center of the arrow, measured from the leading edge of the popover body.
    @Published var arrowCenterX: CGFloat = 0
}

/// Popover body plus top arrow drawn as a single continuous path.
///
/// `NSPopover` renders its arrow with a system vibrancy material that never matches Kalo's
/// near-opaque background, leaving a translucent gray wedge under the menu bar. Drawing the
/// chrome ourselves keeps the arrow pixel-identical to the body in every appearance and over
/// any wallpaper or app window.
struct PopoverChromeShape: Shape {
    var cornerRadius: CGFloat = 12
    var arrowWidth: CGFloat = 24
    var arrowHeight: CGFloat = 10
    var arrowCenterX: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let bodyRect = CGRect(
            x: rect.minX,
            y: rect.minY + arrowHeight,
            width: rect.width,
            height: max(0, rect.height - arrowHeight)
        )
        let radius = min(cornerRadius, bodyRect.width / 2, bodyRect.height / 2)
        let left = bodyRect.minX
        let right = bodyRect.maxX
        let top = bodyRect.minY
        let bottom = bodyRect.maxY
        let tipY = rect.minY

        let halfArrow = arrowWidth / 2
        let minCenter = left + radius + halfArrow
        let maxCenter = right - radius - halfArrow
        let centerX = min(max(arrowCenterX, minCenter), max(left + halfArrow, maxCenter))

        var path = Path()
        path.move(to: CGPoint(x: left, y: top + radius))
        path.addArc(
            center: CGPoint(x: left + radius, y: top + radius),
            radius: radius,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: centerX - halfArrow, y: top))
        path.addLine(to: CGPoint(x: centerX - 2.2, y: tipY + 1.8))
        path.addQuadCurve(
            to: CGPoint(x: centerX + 2.2, y: tipY + 1.8),
            control: CGPoint(x: centerX, y: tipY)
        )
        path.addLine(to: CGPoint(x: centerX + halfArrow, y: top))
        path.addLine(to: CGPoint(x: right - radius, y: top))
        path.addArc(
            center: CGPoint(x: right - radius, y: top + radius),
            radius: radius,
            startAngle: .degrees(270),
            endAngle: .degrees(360),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: right, y: bottom - radius))
        path.addArc(
            center: CGPoint(x: right - radius, y: bottom - radius),
            radius: radius,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: left + radius, y: bottom))
        path.addArc(
            center: CGPoint(x: left + radius, y: bottom - radius),
            radius: radius,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

/// Wraps the popover content in the custom chrome and reserves transparent margin for the shadow.
struct PopoverChromeView<Content: View>: View {
    @ObservedObject var model: PopoverChromeModel
    let cornerRadius: CGFloat
    let arrowWidth: CGFloat
    let arrowHeight: CGFloat
    let shadowPadding: CGFloat
    let content: Content

    var body: some View {
        ZStack(alignment: .top) {
            PopoverChromeShape(
                cornerRadius: cornerRadius,
                arrowWidth: arrowWidth,
                arrowHeight: arrowHeight,
                arrowCenterX: shadowPadding + model.arrowCenterX
            )
            .fill(Design.popoverBackground)
            .overlay(
                PopoverChromeShape(
                    cornerRadius: cornerRadius,
                    arrowWidth: arrowWidth,
                    arrowHeight: arrowHeight,
                    arrowCenterX: shadowPadding + model.arrowCenterX
                )
                .stroke(Design.popoverHairline, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.22), radius: 10, x: 0, y: 4)

            content
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, arrowHeight)
        }
        .padding(shadowPadding)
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
        // Coalesce rapid layout changes and defer resizing until after the layout pass.
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isReportScheduled = false
            self.onPreferredSizeChange?(self.pendingSize)
        }
    }
}

/// Shared geometry for the custom popover chrome.
enum PopoverChromeMetrics {
    static let cornerRadius: CGFloat = 12
    static let arrowWidth: CGFloat = 24
    static let arrowHeight: CGFloat = 10
    static let shadowPadding: CGFloat = 18

    static func panelHeight(contentHeight: CGFloat) -> CGFloat {
        contentHeight + arrowHeight + shadowPadding * 2
    }

    /// Resizes a panel to fit new content while keeping its top edge (and arrow tip) anchored.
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
        level = .popUpMenu
        hidesOnDeactivate = false
        isMovable = false
        isMovableByWindowBackground = false
        animationBehavior = .none
        collectionBehavior = [.moveToActiveSpace, .transient, .ignoresCycle, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
    }
}

/// Owns the calendar panel, positions it under the status item, and keeps the arrow aligned
/// with the status item button.
@MainActor
final class PopoverPanelController {
    private let panel: PopoverPanel
    private let hostingController: PopoverHostingController<PopoverChromeView<AnyView>>
    private let model = PopoverChromeModel()
    private var escapeMonitor: Any?

    /// Invoked when the panel asks to close (e.g. Escape pressed).
    var onRequestClose: (() -> Void)?

    var isShown: Bool { panel.isVisible }

    init<Content: View>(@ViewBuilder content: () -> Content) {
        panel = PopoverPanel()
        hostingController = PopoverHostingController(
            rootView: PopoverChromeView(
                model: model,
                cornerRadius: PopoverChromeMetrics.cornerRadius,
                arrowWidth: PopoverChromeMetrics.arrowWidth,
                arrowHeight: PopoverChromeMetrics.arrowHeight,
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
        let chromeHeight = PopoverChromeMetrics.arrowHeight + PopoverChromeMetrics.shadowPadding * 2
        let idealContentHeight = max(0, ideal.height - chromeHeight)
        let size = NSSize(
            width: max(ideal.width, bodyWidth + PopoverChromeMetrics.shadowPadding * 2),
            height: PopoverChromeMetrics.panelHeight(contentHeight: idealContentHeight)
        )

        guard let buttonWindow = button.window else { return }
        let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero

        // Keep the popover body inside the screen while the arrow keeps pointing at the status item.
        let margin: CGFloat = 8
        var bodyMinX = anchor.midX - bodyWidth / 2
        bodyMinX = min(
            max(bodyMinX, visible.minX + margin),
            max(visible.minX + margin, visible.maxX - margin - bodyWidth))
        let originX = (bodyMinX - PopoverChromeMetrics.shadowPadding).rounded()

        // The arrow tip touches the bottom edge of the menu bar item.
        let originY = (anchor.minY + PopoverChromeMetrics.shadowPadding - size.height).rounded()

        model.arrowCenterX = anchor.midX - bodyMinX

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

    /// Follows SwiftUI content height changes (date switching, event list, update banner) while
    /// keeping the panel anchored under the menu bar item.
    private func resizePanel(preferredSize: CGSize) {
        let chromeHeight = PopoverChromeMetrics.arrowHeight + PopoverChromeMetrics.shadowPadding * 2
        let contentHeight = max(0, preferredSize.height - chromeHeight)
        guard panel.isVisible, contentHeight > 0 else { return }
        let newFrame = PopoverChromeMetrics.resizedFrame(current: panel.frame, contentHeight: contentHeight)
        guard abs(panel.frame.height - newFrame.height) > 0.5 else { return }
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
