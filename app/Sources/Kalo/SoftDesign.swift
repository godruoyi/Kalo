import AppKit
import SwiftUI

/// Design tokens and sculpted 3D Soft-UI surfaces for the "Soft" popover style.
///
/// Both Light and Dark share the exact same tactile neumorphic design language:
/// a soft matte chassis (cool off-white in Light, velvety graphite in Dark), a single
/// top-left directional light source, deeply carved recessed wells, pillowy extruded
/// controls, and a warm coral-orange accent.
enum SoftDesign {
    static let cornerRadius: CGFloat = 18
    static let panelRadius: CGFloat = 14
    static let cardRadius: CGFloat = 11.5
    static let controlRadius: CGFloat = 8

    // MARK: - Surfaces

    /// Base matte chassis color (calibrated directly to reference pearl silver-gray in Light
    /// and matching velvety graphite in Dark).
    static let surface = dynamic("kaloSoftSurface", light: 0xE5E9EE, dark: 0x252930)
    static let insetPanel = dynamic("kaloSoftInsetPanel", light: 0xDCE0E7, dark: 0x1E2228)
    static let raisedPill = dynamic("kaloSoftRaisedPill", light: 0xECEFF3, dark: 0x2D313A)
    static let controlFill = dynamic("kaloSoftControlFill", light: 0xD9DEE6, dark: 0x1C2026)
    static let hairline = dynamic("kaloSoftHairline", light: 0xCFD5DE, dark: 0x343944)

    // MARK: - Text

    static let primaryText = dynamic("kaloSoftPrimaryText", light: 0x2C313A, dark: 0xEEF1F6)
    static let secondaryText = dynamic("kaloSoftSecondaryText", light: 0x7A818E, dark: 0x9AA2B2)
    static let tertiaryText = dynamic("kaloSoftTertiaryText", light: 0xA0A6B2, dark: 0x6B7282)

    // MARK: - Accent

    /// Unified warm coral-orange accent across both Light and Dark.
    static let accent = dynamic("kaloSoftAccent", light: 0xEC663C, dark: 0xFF7A45)
    static let accentFill = dynamic("kaloSoftAccentFill", light: 0xE35C32, dark: 0xF06834)
    static let accentForeground = dynamic(
        "kaloSoftAccentForeground", light: 0xFFFFFF, dark: 0xFFFFFF)

    // MARK: - Shadow & Highlight Tints

    /// Neutral-cool dove-gray shadow tint for Light mode (sampled directly from reference).
    static let lightShadowTint = Color(hex: 0xB6BDC8)
    static let lightDeepShadowTint = Color(hex: 0x9EA6B4)

    /// Velvety slate highlight tint for Dark mode (keeps highlights soft, never chalky).
    static let darkHighlightTint = Color(hex: 0x4E5666)
    static let darkSoftRimTint = Color(hex: 0x646E82)

    static func chromeGradient(isDark: Bool) -> LinearGradient {
        LinearGradient(
            colors: isDark
                ? [Color(hex: 0x2A2E36), Color(hex: 0x24282F), Color(hex: 0x1F2329)]
                : [Color(hex: 0xEEF0F4), Color(hex: 0xE4E8ED), Color(hex: 0xDEE2E9)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func chromeBorderGradient(isDark: Bool) -> LinearGradient {
        LinearGradient(
            colors: isDark
                ? [
                    Color.white.opacity(0.14),
                    Color.white.opacity(0.05),
                    Color.black.opacity(0.32),
                ]
                : [
                    Color.white.opacity(0.88),
                    Color.white.opacity(0.38),
                    Color.black.opacity(0.06),
                ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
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

/// Depth preset for recessed soft wells.
enum SoftInsetDepth {
    /// Deeply carved container (calendar month tray).
    case deep
    /// Medium carved trough (event & reminder cards, permission cards).
    case medium
    /// Shallow carved track (compact segmented / nav track).
    case shallow
}

/// Recessed / debossed soft surface with true multi-layer CoreGraphics inner shadows:
/// a broad cool/dark shadow from top-left, a tighter crease under the top-left lip,
/// and a soft bounce highlight along the bottom-right wall.
struct SoftInsetSurface<Content: View>: View {
    var cornerRadius: CGFloat = SoftDesign.panelRadius
    var depth: SoftInsetDepth = .medium
    var tint: Color? = nil
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let metrics = insetMetrics

        content()
            .background(
                ZStack {
                    shape
                        .fill(
                            floorGradient
                                .shadow(
                                    .inner(
                                        color: darkShadowColor(opacity: metrics.broadDarkOpacity),
                                        radius: metrics.broadRadius,
                                        x: metrics.broadOffset.width,
                                        y: metrics.broadOffset.height
                                    )
                                )
                                .shadow(
                                    .inner(
                                        color: darkShadowColor(opacity: metrics.tightDarkOpacity),
                                        radius: metrics.tightRadius,
                                        x: metrics.tightOffset.width,
                                        y: metrics.tightOffset.height
                                    )
                                )
                                .shadow(
                                    .inner(
                                        color: lightHighlightColor(
                                            opacity: metrics.broadLightOpacity),
                                        radius: metrics.highlightRadius,
                                        x: -metrics.broadOffset.width,
                                        y: -metrics.broadOffset.height
                                    )
                                )
                                .shadow(
                                    .inner(
                                        color: lightHighlightColor(
                                            opacity: metrics.tightLightOpacity),
                                        radius: metrics.tightHighlightRadius,
                                        x: -metrics.tightOffset.width,
                                        y: -metrics.tightOffset.height
                                    )
                                )
                        )

                    if let tint {
                        shape.fill(tint)
                    }
                }
            )
            // Directional carved lip bevel: shaded at top-left, catch-light at bottom-right.
            .overlay(
                shape
                    .strokeBorder(
                        LinearGradient(
                            colors: isDark
                                ? [
                                    Color.black.opacity(0.55),
                                    Color.black.opacity(0.14),
                                    SoftDesign.darkHighlightTint.opacity(0.28),
                                    Color.white.opacity(0.16),
                                ]
                                : [
                                    SoftDesign.lightDeepShadowTint.opacity(0.28),
                                    SoftDesign.lightShadowTint.opacity(0.08),
                                    Color.white.opacity(0.55),
                                    Color.white.opacity(0.96),
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
                    .allowsHitTesting(false)
            )
    }

    private var floorGradient: LinearGradient {
        LinearGradient(
            colors: isDark
                ? [Color(hex: 0x1A1D23), Color(hex: 0x1F232A), Color(hex: 0x242931)]
                : [Color(hex: 0xD6DBE3), Color(hex: 0xDDE1E8), Color(hex: 0xE7E9EF)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func darkShadowColor(opacity: Double) -> Color {
        isDark
            ? Color.black.opacity(opacity)
            : SoftDesign.lightDeepShadowTint.opacity(opacity)
    }

    private func lightHighlightColor(opacity: Double) -> Color {
        isDark
            ? SoftDesign.darkSoftRimTint.opacity(opacity)
            : Color.white.opacity(opacity)
    }

    private struct InsetMetrics {
        let broadRadius: CGFloat
        let broadOffset: CGSize
        let broadDarkOpacity: Double
        let tightRadius: CGFloat
        let tightOffset: CGSize
        let tightDarkOpacity: Double
        let highlightRadius: CGFloat
        let broadLightOpacity: Double
        let tightHighlightRadius: CGFloat
        let tightLightOpacity: Double
    }

    private var insetMetrics: InsetMetrics {
        switch depth {
        case .deep:
            return InsetMetrics(
                broadRadius: 8,
                broadOffset: CGSize(width: 4, height: 5),
                broadDarkOpacity: isDark ? 0.72 : 0.62,
                tightRadius: 2.5,
                tightOffset: CGSize(width: 1.5, height: 2),
                tightDarkOpacity: isDark ? 0.78 : 0.44,
                highlightRadius: isDark ? 5.5 : 6.5,
                broadLightOpacity: isDark ? 0.42 : 0.96,
                tightHighlightRadius: 1.4,
                tightLightOpacity: isDark ? 0.48 : 1.0
            )
        case .medium:
            return InsetMetrics(
                broadRadius: 6,
                broadOffset: CGSize(width: 3, height: 3.8),
                broadDarkOpacity: isDark ? 0.66 : 0.56,
                tightRadius: 2.0,
                tightOffset: CGSize(width: 1.2, height: 1.6),
                tightDarkOpacity: isDark ? 0.72 : 0.38,
                highlightRadius: isDark ? 4.5 : 5.0,
                broadLightOpacity: isDark ? 0.38 : 0.94,
                tightHighlightRadius: 1.2,
                tightLightOpacity: isDark ? 0.44 : 1.0
            )
        case .shallow:
            return InsetMetrics(
                broadRadius: 4,
                broadOffset: CGSize(width: 1.8, height: 2.4),
                broadDarkOpacity: isDark ? 0.62 : 0.50,
                tightRadius: 1.5,
                tightOffset: CGSize(width: 0.9, height: 1.2),
                tightDarkOpacity: isDark ? 0.68 : 0.34,
                highlightRadius: isDark ? 3.2 : 3.5,
                broadLightOpacity: isDark ? 0.34 : 0.92,
                tightHighlightRadius: 1.0,
                tightLightOpacity: isDark ? 0.40 : 0.98
            )
        }
    }
}

/// Elevation preset for raised / extruded soft controls.
enum SoftRaiseLevel {
    /// Prominent pill or selected day tile sitting inside a recessed well.
    case prominent
    /// Standard tactile button (Join pill, Today thumb, menu button).
    case standard
    /// Compact small control (filter pill, small icon button).
    case compact
}

/// Raised / extruded soft background with dual-lobe neumorphic shadows (top-left highlight +
/// bottom-right cast shadow) and a directional specular rim bevel.
struct SoftRaisedBackground: View {
    var cornerRadius: CGFloat = SoftDesign.controlRadius
    var level: SoftRaiseLevel = .standard
    var accentTint: Color? = nil
    var solidFill: LinearGradient? = nil

    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let m = raiseMetrics

        ZStack {
            shape
                .fill(solidFill ?? baseGradient)
                // Cast shadow toward bottom-right.
                .shadow(
                    color: isDark
                        ? Color.black.opacity(m.darkShadowOpacity)
                        : SoftDesign.lightDeepShadowTint.opacity(m.lightShadowOpacity),
                    radius: m.shadowRadius,
                    x: m.shadowOffset.width,
                    y: m.shadowOffset.height
                )
                // Soft highlight lift toward top-left.
                .shadow(
                    color: isDark
                        ? SoftDesign.darkSoftRimTint.opacity(m.darkHighlightOpacity)
                        : Color.white.opacity(m.lightHighlightOpacity),
                    radius: m.highlightRadius,
                    x: -m.highlightOffset.width,
                    y: -m.highlightOffset.height
                )

            if let accentTint {
                shape.fill(accentTint)
            }
        }
        .overlay(
            shape
                .strokeBorder(
                    LinearGradient(
                        colors: solidFill != nil
                            ? [
                                Color.white.opacity(isDark ? 0.28 : 0.45),
                                Color.white.opacity(0.08),
                                Color.black.opacity(isDark ? 0.30 : 0.14),
                            ]
                            : (isDark
                                ? [
                                    Color.white.opacity(0.20),
                                    Color.white.opacity(0.05),
                                    Color.black.opacity(0.32),
                                ]
                                : [
                                    Color.white.opacity(0.98),
                                    Color.white.opacity(0.40),
                                    SoftDesign.lightShadowTint.opacity(0.22),
                                ]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
                .allowsHitTesting(false)
        )
    }

    private var baseGradient: LinearGradient {
        LinearGradient(
            colors: isDark
                ? [Color(hex: 0x343944), Color(hex: 0x2C3039), Color(hex: 0x252931)]
                : [Color(hex: 0xF3F5F8), Color(hex: 0xEAECEF), Color(hex: 0xDFE3EA)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private struct RaiseMetrics {
        let shadowRadius: CGFloat
        let shadowOffset: CGSize
        let lightShadowOpacity: Double
        let darkShadowOpacity: Double
        let highlightRadius: CGFloat
        let highlightOffset: CGSize
        let lightHighlightOpacity: Double
        let darkHighlightOpacity: Double
    }

    private var raiseMetrics: RaiseMetrics {
        switch level {
        case .prominent:
            return RaiseMetrics(
                shadowRadius: 5.8,
                shadowOffset: CGSize(width: 2.6, height: 3.8),
                lightShadowOpacity: 0.66,
                darkShadowOpacity: 0.68,
                highlightRadius: isDark ? 3.5 : 4.2,
                highlightOffset: CGSize(width: 2.0, height: 2.0),
                lightHighlightOpacity: 1.0,
                darkHighlightOpacity: 0.36
            )
        case .standard:
            return RaiseMetrics(
                shadowRadius: 4.0,
                shadowOffset: CGSize(width: 1.8, height: 2.6),
                lightShadowOpacity: 0.52,
                darkShadowOpacity: 0.58,
                highlightRadius: isDark ? 2.4 : 2.8,
                highlightOffset: CGSize(width: 1.4, height: 1.4),
                lightHighlightOpacity: 0.96,
                darkHighlightOpacity: 0.30
            )
        case .compact:
            return RaiseMetrics(
                shadowRadius: 2.8,
                shadowOffset: CGSize(width: 1.3, height: 1.8),
                lightShadowOpacity: 0.45,
                darkShadowOpacity: 0.50,
                highlightRadius: isDark ? 1.8 : 2.0,
                highlightOffset: CGSize(width: 1.0, height: 1.0),
                lightHighlightOpacity: 0.94,
                darkHighlightOpacity: 0.25
            )
        }
    }
}

/// Subtle debossed groove divider that looks gently pressed into the soft matte chassis.
struct SoftDebossedDivider: View {
    @Environment(\.colorScheme) private var colorScheme
    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(
                    isDark
                        ? Color.black.opacity(0.45)
                        : SoftDesign.lightDeepShadowTint.opacity(0.24)
                )
                .frame(height: 0.5)
            Rectangle()
                .fill(
                    isDark
                        ? Color.white.opacity(0.09)
                        : Color.white.opacity(0.88)
                )
                .frame(height: 0.5)
        }
        .padding(.horizontal, 12)
    }
}
