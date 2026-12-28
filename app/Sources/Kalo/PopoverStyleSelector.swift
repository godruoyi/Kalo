import SwiftUI

/// Two-way popover style picker with miniature previews (Classic / Soft).
struct PopoverStyleSelector: View {
    @Binding var selection: PopoverStyle

    private static let order: [PopoverStyle] = [.classic, .soft]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Self.order) { style in
                option(style)
            }
        }
    }

    private func option(_ style: PopoverStyle) -> some View {
        let selected = selection == style
        return Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                selection = style
            }
        } label: {
            VStack(spacing: 4) {
                preview(style)
                    .frame(width: 64, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                selected ? Color.accentColor : Design.hairline,
                                lineWidth: selected ? 2 : 0.75
                            )
                    )

                Text(L.t(style.titleKey))
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .withoutFocusRing()
    }

    @ViewBuilder
    private func preview(_ style: PopoverStyle) -> some View {
        switch style {
        case .classic:
            ZStack {
                Color(hex: 0x1C1C1E)
                VStack(spacing: 2.5) {
                    HStack(spacing: 2) {
                        ForEach(0..<7, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 1)
                                .fill(Color.white.opacity(0.22))
                                .frame(width: 5, height: 5)
                        }
                    }
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 38, height: 2)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 38, height: 2)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.accentColor.opacity(0.9))
                        .frame(width: 22, height: 3)
                }
                .padding(4)
            }

        case .soft:
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0xF3F6FA), Color(hex: 0xE5EAF2)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                VStack(spacing: 3) {
                    // Header bar
                    HStack {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color(hex: 0x252B36))
                            .frame(width: 18, height: 2.5)
                        Spacer()
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(hex: 0xF8FAFD))
                            .frame(width: 14, height: 4)
                            .shadow(color: Color(hex: 0x8D9DB5).opacity(0.45), radius: 1, x: 0.7, y: 0.8)
                    }
                    .padding(.horizontal, 4)

                    // Recessed calendar well with raised selected tile
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(
                            Color(hex: 0xE5EAF2)
                                .shadow(.inner(color: Color(hex: 0x8C9CB4).opacity(0.55), radius: 2, x: 1, y: 1.5))
                                .shadow(.inner(color: .white.opacity(0.95), radius: 1.5, x: -1, y: -1))
                        )
                        .frame(height: 16)
                        .overlay(
                            HStack(spacing: 2) {
                                ForEach(0..<7, id: \.self) { index in
                                    if index == 4 {
                                        RoundedRectangle(cornerRadius: 1.5)
                                            .fill(Color(hex: 0xFAFBFD))
                                            .frame(width: 6, height: 7)
                                            .shadow(
                                                color: Color(hex: 0x8C9CB4).opacity(0.55),
                                                radius: 1.2,
                                                x: 0.8,
                                                y: 1
                                            )
                                            .overlay(
                                                Circle()
                                                    .fill(Color(hex: 0xEB5E28))
                                                    .frame(width: 2.2, height: 2.2)
                                            )
                                    } else {
                                        RoundedRectangle(cornerRadius: 1)
                                            .fill(Color(hex: 0x252B36).opacity(0.45))
                                            .frame(width: 4, height: 4)
                                    }
                                }
                            }
                        )
                        .padding(.horizontal, 4)

                    // Recessed event trough
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(
                            Color(hex: 0xE5EAF2)
                                .shadow(.inner(color: Color(hex: 0x8C9CB4).opacity(0.5), radius: 1.8, x: 1, y: 1.2))
                                .shadow(.inner(color: .white.opacity(0.95), radius: 1.2, x: -0.8, y: -0.8))
                        )
                        .frame(height: 9)
                        .overlay(
                            HStack(spacing: 3) {
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(Color(hex: 0xEB5E28))
                                    .frame(width: 1.5, height: 5)
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(Color(hex: 0x6F7887).opacity(0.55))
                                    .frame(width: 22, height: 2)
                                Spacer()
                            }
                            .padding(.horizontal, 3)
                        )
                        .padding(.horizontal, 4)
                }
                .padding(.vertical, 4)
            }
        }
    }
}
