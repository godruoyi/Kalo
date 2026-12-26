import AppKit
import Foundation
import SwiftUI

/// Shared design tokens and settings UI primitives (adaptive Light/Dark, aligned with native macOS glass and grouped cards).
enum Design {
    static let popoverWidth: CGFloat = 320

    // Settings window geometry
    static let settingsWidth: CGFloat = 760
    static let settingsHeight: CGFloat = 580
    static let sidebarWidth: CGFloat = 200
    static let sidebarTopPadding: CGFloat = 44
    static let contentMaxWidth: CGFloat = 520
    static let pagePadding: CGFloat = 26
    static let cardRadius: CGFloat = 10
    static let sectionSpacing: CGFloat = 20

    // Surfaces
    static let settingsSurface = dynamic("kaloSettingsSurface", light: 0xF5F5F7, dark: 0x1E1E1F)
    static let settingsCardFill = dynamic("kaloSettingsCardFill", light: 0xFFFFFF, dark: 0x28282B)
    static let settingsSidebarFallback = dynamic("kaloSettingsSidebarFallback", light: 0xECECEF, dark: 0x242426)

    static let settingsCardStroke = Color(
        nsColor: NSColor(name: "kaloSettingsCardStroke") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.08)
                : NSColor.black.withAlphaComponent(0.07)
        }
    )

    static let settingsRowDivider = Color(
        nsColor: NSColor(name: "kaloSettingsRowDivider") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.07)
                : NSColor.black.withAlphaComponent(0.065)
        }
    )

    static let settingsControlFill = Color(
        nsColor: NSColor(name: "kaloSettingsControlFill") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.07)
                : NSColor.black.withAlphaComponent(0.045)
        }
    )

    static let hairline = Color(
        nsColor: NSColor(name: "kaloHairline") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.09)
                : NSColor.black.withAlphaComponent(0.09)
        }
    )

    /// Near-opaque adaptive popover background so text stays readable over any wallpaper/window.
    static let popoverBackground = Color(
        nsColor: NSColor(name: "kaloPopoverBackground") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255, alpha: 0.95)
                : NSColor(srgbRed: 0xF8 / 255, green: 0xF8 / 255, blue: 0xFA / 255, alpha: 0.96)
        }
    )

    static let popoverCardFill = Color(
        nsColor: NSColor(name: "kaloPopoverCardFill") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.07)
                : NSColor.black.withAlphaComponent(0.035)
        }
    )

    static let popoverCardHoverFill = Color(
        nsColor: NSColor(name: "kaloPopoverCardHoverFill") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.11)
                : NSColor.black.withAlphaComponent(0.065)
        }
    )

    static let popoverCardStroke = Color(
        nsColor: NSColor(name: "kaloPopoverCardStroke") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.09)
                : NSColor.black.withAlphaComponent(0.065)
        }
    )

    /// Neutral control surface (e.g. Today button) used on top of cards.
    static let popoverControlFill = Color(
        nsColor: NSColor(name: "kaloPopoverControlFill") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.12)
                : NSColor.white.withAlphaComponent(0.96)
        }
    )

    static let popoverHairline = Color(
        nsColor: NSColor(name: "kaloPopoverHairline") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.10)
                : NSColor.black.withAlphaComponent(0.08)
        }
    )

    static let popoverSecondaryText = Color(
        nsColor: NSColor(name: "kaloPopoverSecondaryText") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0xEB / 255, green: 0xEB / 255, blue: 0xF5 / 255, alpha: 0.68)
                : NSColor(srgbRed: 0x3C / 255, green: 0x3C / 255, blue: 0x43 / 255, alpha: 0.80)
        }
    )

    /// Auxiliary text: lunar labels, world-clock offsets, and past-event times.
    static let popoverAuxiliaryText = dynamic("kaloPopoverAuxiliaryText", light: 0x707077, dark: 0x8A8A93)

    static let popoverTertiaryText = Color(
        nsColor: NSColor(name: "kaloPopoverTertiaryText") { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0xEB / 255, green: 0xEB / 255, blue: 0xF5 / 255, alpha: 0.35)
                : NSColor(srgbRed: 0x3C / 255, green: 0x3C / 255, blue: 0x43 / 255, alpha: 0.52)
        }
    )

    static let festivalRed = dynamic("kaloFestivalRed", light: 0xBE2222, dark: 0xF57B7B)
    static let secondaryHolidayTint = dynamic("kaloSecondaryHolidayTint", light: 0x5B46B8, dark: 0xA99BFF)
    static let workdayOrange = dynamic("kaloWorkdayOrange", light: 0xA84B08, dark: 0xE59A42)
    static let solarTermGreen = dynamic("kaloSolarTermGreen", light: 0x1F7A4C, dark: 0x47B881)
    /// Solid green background that carries white text (Now capsule, green Join buttons).
    static let liveActionGreen = dynamic("kaloLiveActionGreen", light: 0x15803D, dark: 0x1A8742)
    /// Green text/indicator drawn directly on the popover background.
    static let liveTextGreen = dynamic("kaloLiveTextGreen", light: 0x15803D, dark: 0x4ADE80)
    static let clockDaySun = dynamic("kaloClockDaySun", light: 0xD27005, dark: 0xF5A623)
    static let clockNightMoon = dynamic("kaloClockNightMoon", light: 0x5856D6, dark: 0x8E8CF8)

    static let lightPopoverBase = NSColor(srgbRed: 0xF8 / 255, green: 0xF8 / 255, blue: 0xFA / 255, alpha: 1)
    static let darkPopoverBase = NSColor(srgbRed: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255, alpha: 1)

    static func relativeLuminance(_ color: NSColor) -> CGFloat {
        let rgb = color.usingColorSpace(.sRGB) ?? color
        func linear(_ c: CGFloat) -> CGFloat {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(rgb.redComponent)
            + 0.7152 * linear(rgb.greenComponent)
            + 0.0722 * linear(rgb.blueComponent)
    }

    static func contrastRatio(_ a: NSColor, _ b: NSColor) -> CGFloat {
        let la = relativeLuminance(a)
        let lb = relativeLuminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// Darkens/lightens an EventKit calendar color just enough to keep 3:1 non-text contrast.
    static func adjustedEventColor(_ color: NSColor, isDark: Bool) -> NSColor {
        let base = color.usingColorSpace(.sRGB) ?? color
        let background = isDark ? darkPopoverBase : lightPopoverBase
        if contrastRatio(base, background) >= 3.0 { return base }
        let blend: NSColor = isDark ? .white : .black
        var fraction: CGFloat = 0.08
        while fraction <= 0.8 {
            if let candidate = base.blended(withFraction: fraction, of: blend)?.usingColorSpace(.sRGB),
               contrastRatio(candidate, background) >= 3.0 {
                return candidate
            }
            fraction += 0.08
        }
        return base.blended(withFraction: 0.8, of: blend)?.usingColorSpace(.sRGB) ?? base
    }

    static func readableEventColor(_ color: NSColor) -> Color {
        let suffix = color.description.replacingOccurrences(of: " ", with: "_")
        let dynamic = NSColor(name: NSColor.Name("kaloReadableEvent-\(suffix)")) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return adjustedEventColor(color, isDark: isDark)
        }
        return Color(nsColor: dynamic)
    }

    /// Relative luminance above which white text falls below 3:1 on an accent background.
    static let accentDarkForegroundThreshold: CGFloat = 0.30

    /// Picks white or dark text for content drawn on a system-accent background.
    static func accentForegroundColor(for accent: NSColor) -> NSColor {
        let resolved = accent.usingColorSpace(.sRGB) ?? accent
        return relativeLuminance(resolved) > accentDarkForegroundThreshold
            ? NSColor(srgbRed: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255, alpha: 1)
            : .white
    }

    static var accentForeground: Color {
        let dynamic = NSColor(name: "kaloAccentForeground") { _ in
            let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? NSColor.controlAccentColor
            return accentForegroundColor(for: accent)
        }
        return Color(nsColor: dynamic)
    }

    private static func dynamic(_ name: String, light: UInt32, dark: UInt32) -> Color {
        func ns(_ hex: UInt32) -> NSColor {
            NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        }
        return Color(
            nsColor: NSColor(name: NSColor.Name(name)) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? ns(dark) : ns(light)
            }
        )
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

extension View {
    @ViewBuilder
    func withoutFocusRing() -> some View {
        if #available(macOS 14.0, *) {
            focusEffectDisabled()
        } else {
            self
        }
    }
}

/// Native macOS translucent sidebar material.
struct SidebarMaterialView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Completely hides the enclosing `NSScrollView` scrollbars of an outer SwiftUI `ScrollView`
/// (even when macOS is configured to "Always show scroll bars"), while preserving smooth trackpad and mouse wheel scrolling.
struct ScrollViewScrollerHider: NSViewRepresentable {
    final class ProbeView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            hideEnclosingScroller()
        }

        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            hideEnclosingScroller()
        }

        override func layout() {
            super.layout()
            hideEnclosingScroller()
        }

        private func hideEnclosingScroller() {
            var cur: NSView? = superview
            while let v = cur {
                if let sv = v as? NSScrollView {
                    if sv.hasVerticalScroller { sv.hasVerticalScroller = false }
                    if sv.hasHorizontalScroller { sv.hasHorizontalScroller = false }
                    if sv.scrollerStyle != .overlay { sv.scrollerStyle = .overlay }
                    sv.autohidesScrollers = true
                    break
                }
                cur = v.superview
            }
        }
    }

    func makeNSView(context: Context) -> ProbeView { ProbeView() }
    func updateNSView(_ nsView: ProbeView, context: Context) {}
}

/// Settings section container (optional header, rounded card, and optional footer).
struct SettingsGroup<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title, !title.isEmpty {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }

            VStack(spacing: 0) {
                content()
            }
            .background(
                RoundedRectangle(cornerRadius: Design.cardRadius, style: .continuous)
                    .fill(Design.settingsCardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Design.cardRadius, style: .continuous)
                    .strokeBorder(Design.settingsCardStroke, lineWidth: 1)
            )

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
        }
    }
}

/// Inset divider between rows inside a settings card.
struct SettingsRowDivider: View {
    var inset: CGFloat = 14

    var body: some View {
        Rectangle()
            .fill(Design.settingsRowDivider)
            .frame(height: 1)
            .padding(.leading, inset)
    }
}

/// Standard settings row: title and optional description on the left, aligned controls on the right.
struct SettingRow<Control: View>: View {
    let label: String
    var description: String? = nil
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(label)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.primary)
                if let description, !description.isEmpty {
                    Text(description)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                control()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10.5)
    }
}

/// Compact pill-style segmented control.
struct PillSegmentedControl<Option: Identifiable & Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { opt in
                let isSelected = opt == selection
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        selection = opt
                    }
                } label: {
                    Text(label(opt))
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                    .fill(Design.settingsCardFill)
                                    .shadow(color: .black.opacity(0.08), radius: 1.5, y: 0.5)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .withoutFocusRing()
            }
        }
        .padding(2.5)
        .background(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .fill(Design.settingsControlFill)
        )
    }
}

/// Compact switch toggle wrapper.
struct SettingSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn)
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
    }
}

/// Three-way appearance picker styled like macOS System Settings mini window thumbnails (Light / Dark / System).
struct AppearanceSelector: View {
    @Binding var selection: AppAppearance

    private static let order: [AppAppearance] = [.light, .dark, .system]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Self.order) { mode in
                option(mode)
            }
        }
    }

    private func option(_ mode: AppAppearance) -> some View {
        let selected = selection == mode
        return Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                selection = mode
            }
        } label: {
            VStack(spacing: 5) {
                thumbnail(mode)
                    .frame(width: 68, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                selected ? Color.accentColor : Design.hairline,
                                lineWidth: selected ? 2 : 0.75
                            )
                    )

                Text(L.t(mode.titleKey))
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .withoutFocusRing()
    }

    @ViewBuilder
    private func thumbnail(_ mode: AppAppearance) -> some View {
        switch mode {
        case .light:
            miniWindow(dark: false)
        case .dark:
            miniWindow(dark: true)
        case .system:
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    miniWindow(dark: true)
                    miniWindow(dark: false)
                        .mask(
                            Rectangle()
                                .frame(width: geo.size.width / 2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        )
                }
            }
        }
    }

    private func miniWindow(dark: Bool) -> some View {
        let wallpaperTop = dark ? Color(hex: 0x263148) : Color(hex: 0xBFD9F8)
        let wallpaperBottom = dark ? Color(hex: 0x1A1E2B) : Color(hex: 0xE6DDF7)
        let windowBg = dark ? Color(hex: 0x2A2A2E) : Color(hex: 0xFFFFFF)
        let sidebarBg = dark ? Color(hex: 0x212124) : Color(hex: 0xECECEF)
        let barColor = dark ? Color.white.opacity(0.18) : Color.black.opacity(0.12)
        let accentBar = Color.accentColor.opacity(dark ? 0.75 : 0.85)

        return ZStack(alignment: .bottomTrailing) {
            LinearGradient(
                colors: [wallpaperTop, wallpaperBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 2) {
                        Circle().fill(Color(hex: 0xFF5F56)).frame(width: 3.5, height: 3.5)
                        Circle().fill(Color(hex: 0xFFBD2E)).frame(width: 3.5, height: 3.5)
                        Circle().fill(Color(hex: 0x27C93F)).frame(width: 3.5, height: 3.5)
                    }
                    .padding(.top, 4)
                    .padding(.leading, 4)

                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(accentBar)
                        .frame(width: 11, height: 3)
                        .padding(.leading, 4)
                        .padding(.top, 2)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(barColor)
                        .frame(width: 9, height: 2.5)
                        .padding(.leading, 4)
                    Spacer(minLength: 0)
                }
                .frame(width: 18)
                .background(sidebarBg)

                VStack(alignment: .leading, spacing: 3.5) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(barColor)
                        .frame(width: 22, height: 3)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                        .frame(height: 10)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                        .frame(height: 8)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 5)
                .padding(.top, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(windowBg)
            }
            .frame(width: 54, height: 35)
            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .strokeBorder(
                        dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10),
                        lineWidth: 0.5
                    )
            )
            .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
            .padding(.trailing, 4)
            .padding(.bottom, 3)
        }
    }
}
