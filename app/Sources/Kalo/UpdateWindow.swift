import AppKit
import SwiftUI

// MARK: - Release Notes Markdown Parser

enum ReleaseNotesBlock: Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case list(ordered: Bool, start: Int, items: [String])
}

enum ReleaseNotesMarkdownParser {
    static func parse(_ markdown: String) -> [ReleaseNotesBlock] {
        let lines = markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var blocks: [ReleaseNotesBlock] = []
        var paragraphLines: [String] = []
        var listItems: [String] = []
        var listOrdered = false
        var listStart = 1

        func flushParagraph() {
            guard !paragraphLines.isEmpty else { return }
            let joined = paragraphLines.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                blocks.append(.paragraph(joined))
            }
            paragraphLines.removeAll()
        }

        func flushList() {
            guard !listItems.isEmpty else { return }
            blocks.append(.list(ordered: listOrdered, start: listStart, items: listItems))
            listItems.removeAll()
        }

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                flushParagraph()
                flushList()
                continue
            }

            if let heading = parseHeading(trimmed) {
                flushParagraph()
                flushList()
                blocks.append(.heading(level: heading.level, text: heading.text))
                continue
            }

            if let bullet = parseUnorderedItem(trimmed) {
                flushParagraph()
                if !listItems.isEmpty && listOrdered {
                    flushList()
                }
                if listItems.isEmpty {
                    listOrdered = false
                    listStart = 1
                }
                listItems.append(bullet)
                continue
            }

            if let ordered = parseOrderedItem(trimmed) {
                flushParagraph()
                if !listItems.isEmpty && !listOrdered {
                    flushList()
                }
                if listItems.isEmpty {
                    listOrdered = true
                    listStart = ordered.number
                }
                listItems.append(ordered.text)
                continue
            }

            flushList()
            paragraphLines.append(trimmed)
        }

        flushParagraph()
        flushList()
        return blocks
    }

    private static func parseHeading(_ line: String) -> (level: Int, text: String)? {
        var level = 0
        for ch in line {
            if ch == "#" && level < 6 {
                level += 1
            } else {
                break
            }
        }
        guard level > 0 else { return nil }
        let idx = line.index(line.startIndex, offsetBy: level)
        guard idx < line.endIndex, line[idx] == " " else { return nil }
        let title = String(line[line.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return nil }
        return (level, title)
    }

    private static func parseUnorderedItem(_ line: String) -> String? {
        for prefix in ["- ", "* ", "• "] {
            if line.hasPrefix(prefix) {
                let text = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                return text.isEmpty ? nil : text
            }
        }
        return nil
    }

    private static func parseOrderedItem(_ line: String) -> (number: Int, text: String)? {
        var idx = line.startIndex
        while idx < line.endIndex, line[idx].isNumber {
            idx = line.index(after: idx)
        }
        guard idx > line.startIndex, idx < line.endIndex, line[idx] == "." else { return nil }
        let afterDot = line.index(after: idx)
        guard afterDot < line.endIndex, line[afterDot] == " " else { return nil }
        guard let num = Int(line[..<idx]) else { return nil }
        let text = String(line[line.index(after: afterDot)...]).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (num, text)
    }
}

// MARK: - Update View Model

@MainActor
final class UpdateModel: ObservableObject {
    @Published var info: UpdateInfo
    let currentVersion: String

    init(info: UpdateInfo, currentVersion: String? = nil) {
        self.info = info
        self.currentVersion = currentVersion ?? Updater.shared.currentVersion
    }

    var entries: [UpdateManifest.ReleaseEntry] {
        info.pendingReleases(currentVersion: currentVersion)
    }

    var downloadSizeText: String? {
        guard let bytes = info.downloadSize, bytes > 0 else { return nil }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    nonisolated static func formatDate(_ iso: String?, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String? {
        guard let iso, !iso.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]

        guard let date = fractional.date(from: iso) ?? standard.date(from: iso) else { return nil }
        let fmt = DateFormatter()
        fmt.locale = locale
        if locale.identifier.lowercased().hasPrefix("zh") {
            fmt.dateFormat = "yyyy年M月d日"
        } else {
            fmt.dateFormat = "MMM d, yyyy"
        }
        return fmt.string(from: date)
    }

    nonisolated static func compactSummary(for notes: String?) -> String {
        let trimmed = (notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return L.t("Under-the-hood stability and reliability improvements.")
        }
        let firstLine = trimmed
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? trimmed
        for prefix in ["- ", "* ", "• "] {
            if firstLine.hasPrefix(prefix) {
                return String(firstLine.dropFirst(prefix.count))
            }
        }
        return firstLine
    }
}

// MARK: - Update Window Content View

struct UpdateView: View {
    @ObservedObject var model: UpdateModel
    @ObservedObject var updater: Updater
    @ObservedObject var settings: Settings
    var onClose: () -> Void
    var onInstall: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            releaseList
            Divider().overlay(Design.settingsRowDivider)
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Design.settingsSurface)
    }

    private var header: some View {
        VStack(spacing: 8) {
            appIcon
                .shadow(color: .black.opacity(0.10), radius: 6, y: 2)

            Text(L.t("A new version of Kalo is available"))
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .padding(.top, 2)

            HStack(spacing: 6) {
                Text("v\(model.currentVersion) → \(model.info.tag)")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(Design.settingsControlFill))

                if model.entries.count > 1 {
                    Text(L.f("%d versions", model.entries.count))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Design.settingsControlFill))
                }

                if let size = model.downloadSizeText {
                    Text("· \(size)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 14)
    }

    private var releaseList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                let entries = model.entries
                ForEach(entries) { entry in
                    let isLatest = entry.tag == model.info.tag
                    if entry.isMaintenance && entries.count > 1 {
                        compactMaintenanceCard(entry)
                    } else {
                        releaseCard(entry, isLatest: isLatest)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func releaseCard(_ entry: UpdateManifest.ReleaseEntry, isLatest: Bool) -> some View {
        let rawNotes = (entry.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let displayNotes = rawNotes.isEmpty
            ? "- \(L.t("Includes bug fixes and improvements."))"
            : rawNotes

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 6) {
                Text(entry.tag)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)

                if isLatest {
                    Text(L.t("Latest"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule().fill(Color.accentColor.opacity(0.12))
                        )
                }

                Spacer(minLength: 0)

                if let date = UpdateModel.formatDate(entry.publishedAt, locale: settings.effectiveLocale) {
                    Text(date)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            ReleaseNotesMarkdownView(text: displayNotes)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Design.settingsCardFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Design.settingsCardStroke, lineWidth: 0.75)
        )
    }

    private func compactMaintenanceCard(_ entry: UpdateManifest.ReleaseEntry) -> some View {
        HStack(spacing: 8) {
            Text(entry.tag)
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)

            Text(UpdateModel.compactSummary(for: entry.notes))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)

            if let date = UpdateModel.formatDate(entry.publishedAt, locale: settings.effectiveLocale) {
                Text(date)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Design.settingsCardFill.opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Design.settingsCardStroke, lineWidth: 0.75)
        )
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if updater.state.isInstalling {
                installProgressView
            } else {
                if let err = updater.installError {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.orange)
                            .padding(.top, 1)
                        Text(err)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 6)
                        Button(L.t("Download from GitHub")) {
                            openReleasePage()
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 11.5))
                    }
                }

                HStack(spacing: 8) {
                    Button(L.t("Remind Me Later")) {
                        onClose()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)

                    if let releaseURL = model.info.releaseURL {
                        Link(L.t("View on GitHub"), destination: releaseURL)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 4)
                    }

                    Spacer(minLength: 0)

                    Button(L.t("Update & Restart")) {
                        onInstall()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var installProgressView: some View {
        let stageInfo = currentStageInfo()

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(stageInfo.label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
                if let progress = stageInfo.progress, progress > 0 {
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            if let progress = stageInfo.progress, progress > 0 {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
            }
        }
    }

    private func currentStageInfo() -> (label: String, progress: Double?) {
        switch updater.state {
        case .downloading(_, let progress):
            if progress > 0 {
                return (L.f("Downloading… %d%%", Int((progress * 100).rounded())), progress)
            }
            return (L.t("Downloading…"), nil)
        case .verifying:
            return (L.t("Verifying signature…"), nil)
        case .installing:
            return (L.t("Installing & restarting…"), nil)
        default:
            return (L.t("Downloading…"), nil)
        }
    }

    @ViewBuilder
    private var appIcon: some View {
        if let icon = NSApp.applicationIconImage {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            Image(systemName: "calendar")
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 56, height: 56)
        }
    }

    private func openReleasePage() {
        let target = model.info.releaseURL ?? model.info.downloadURL
        NSWorkspace.shared.open(target)
    }
}

// MARK: - Release Notes Markdown Renderer

private struct ReleaseNotesMarkdownView: View {
    let text: String
    private let blocks: [ReleaseNotesBlock]

    init(text: String) {
        self.text = text
        self.blocks = ReleaseNotesMarkdownParser.parse(text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: ReleaseNotesBlock) -> some View {
        switch block {
        case .heading(_, let heading):
            inlineText(heading)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.primary)
                .padding(.top, 2)
        case .paragraph(let body):
            inlineText(body)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        case .list(let ordered, let start, let items):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(ordered ? "\(start + idx)." : "•")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        inlineText(item)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.primary.opacity(0.88))
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func inlineText(_ raw: String) -> Text {
        if let attr = try? AttributedString(
            markdown: raw,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attr)
        }
        return Text(raw)
    }
}

// MARK: - Update Window Controller

@MainActor
final class UpdateWindowController: NSObject, NSWindowDelegate {
    static let shared = UpdateWindowController()

    static let windowSize = NSSize(width: 500, height: 460)

    private var window: NSWindow?
    private var model: UpdateModel?

    var isVisible: Bool { window?.isVisible == true }

    func show(_ info: UpdateInfo) {
        if let model {
            model.info = info
            window?.title = L.t("Software Update")
            window?.appearance = Settings.shared.appearance.nsAppearance
        } else {
            let m = UpdateModel(info: info)
            self.model = m

            let size = Self.windowSize
            let w = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            w.title = L.t("Software Update")
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.appearance = Settings.shared.appearance.nsAppearance
            w.contentMinSize = size
            w.contentMaxSize = size
            w.center()

            let hosting = NSHostingView(
                rootView: UpdateView(
                    model: m,
                    updater: Updater.shared,
                    settings: Settings.shared,
                    onClose: { [weak self] in
                        self?.window?.close()
                    },
                    onInstall: {
                        Updater.shared.installAvailableUpdate()
                    }
                )
                .ignoresSafeArea()
            )
            hosting.frame = NSRect(origin: .zero, size: size)
            hosting.autoresizingMask = [.width, .height]
            w.contentView = hosting
            w.delegate = self
            self.window = w
        }

        // Always remain a pure menu bar app (.accessory) without showing a Dock icon.
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applyAppearance(_ appearance: NSAppearance?) {
        window?.appearance = appearance
    }

    func refreshTitle() {
        window?.title = L.t("Software Update")
    }

    func windowWillClose(_ notification: Notification) {}
}
