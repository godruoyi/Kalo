import AppKit
import CryptoKit
import Foundation

// MARK: - Semantic Versioning & Update Manifest

struct SemVer: Comparable, Equatable, Hashable, CustomStringConvertible {
    let major: Int
    let minor: Int
    let patch: Int

    init?(_ raw: String) {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        if let cut = s.firstIndex(where: { $0 == "-" || $0 == "+" }) {
            s = String(s[..<cut])
        }
        let parts = s.split(separator: ".")
        guard parts.count >= 2 && parts.count <= 3 else { return nil }
        guard let maj = Int(parts[0]), let min = Int(parts[1]), maj >= 0, min >= 0 else { return nil }
        let pat: Int
        if parts.count == 3 {
            guard let p = Int(parts[2]), p >= 0 else { return nil }
            pat = p
        } else {
            pat = 0
        }
        self.major = maj
        self.minor = min
        self.patch = pat
    }

    var description: String { "\(major).\(minor).\(patch)" }

    static func < (lhs: SemVer, rhs: SemVer) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

struct UpdateManifest: Codable, Equatable {
    struct Archive: Codable, Equatable {
        let url: String
        let sha256: String
        let size: Int?

        init(url: String, sha256: String, size: Int? = nil) {
            self.url = url
            self.sha256 = sha256
            self.size = size
        }
    }

    struct ReleaseEntry: Codable, Equatable, Identifiable {
        let version: String
        let tag: String
        let publishedAt: String?
        let kind: String?
        let notes: String?
        let releaseURL: String?

        var id: String { tag }
        var isMaintenance: Bool { kind?.lowercased() == "maintenance" }

        init(
            version: String,
            tag: String,
            publishedAt: String? = nil,
            kind: String? = nil,
            notes: String? = nil,
            releaseURL: String? = nil
        ) {
            self.version = version
            self.tag = tag
            self.publishedAt = publishedAt
            self.kind = kind
            self.notes = notes
            self.releaseURL = releaseURL
        }

        private enum CodingKeys: String, CodingKey {
            case version, tag, publishedAt, published_at, kind, notes, releaseURL, release_url
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.version = try c.decode(String.self, forKey: .version)
            self.tag = try c.decodeIfPresent(String.self, forKey: .tag) ?? "v\(self.version)"
            self.publishedAt = try c.decodeIfPresent(String.self, forKey: .publishedAt)
                ?? c.decodeIfPresent(String.self, forKey: .published_at)
            self.kind = try c.decodeIfPresent(String.self, forKey: .kind)
            self.notes = try c.decodeIfPresent(String.self, forKey: .notes)
            self.releaseURL = try c.decodeIfPresent(String.self, forKey: .releaseURL)
                ?? c.decodeIfPresent(String.self, forKey: .release_url)
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(version, forKey: .version)
            try c.encode(tag, forKey: .tag)
            try c.encodeIfPresent(publishedAt, forKey: .publishedAt)
            try c.encodeIfPresent(kind, forKey: .kind)
            try c.encodeIfPresent(notes, forKey: .notes)
            try c.encodeIfPresent(releaseURL, forKey: .releaseURL)
        }
    }

    let version: String
    let tag: String
    let publishedAt: String?
    let releaseURL: String?
    let notes: String?
    let archives: [String: Archive]
    let releases: [ReleaseEntry]?

    init(
        version: String,
        tag: String,
        publishedAt: String? = nil,
        releaseURL: String? = nil,
        notes: String? = nil,
        archives: [String: Archive],
        releases: [ReleaseEntry]? = nil
    ) {
        self.version = version
        self.tag = tag
        self.publishedAt = publishedAt
        self.releaseURL = releaseURL
        self.notes = notes
        self.archives = archives
        self.releases = releases
    }

    private enum CodingKeys: String, CodingKey {
        case version, tag, publishedAt, published_at, releaseURL, release_url, notes, archives, releases
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try c.decode(String.self, forKey: .version)
        self.tag = try c.decodeIfPresent(String.self, forKey: .tag) ?? "v\(self.version)"
        self.publishedAt = try c.decodeIfPresent(String.self, forKey: .publishedAt)
            ?? c.decodeIfPresent(String.self, forKey: .published_at)
        self.releaseURL = try c.decodeIfPresent(String.self, forKey: .releaseURL)
            ?? c.decodeIfPresent(String.self, forKey: .release_url)
        self.notes = try c.decodeIfPresent(String.self, forKey: .notes)
        self.archives = try c.decode([String: Archive].self, forKey: .archives)
        self.releases = try c.decodeIfPresent([ReleaseEntry].self, forKey: .releases)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(tag, forKey: .tag)
        try c.encodeIfPresent(publishedAt, forKey: .publishedAt)
        try c.encodeIfPresent(releaseURL, forKey: .releaseURL)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encode(archives, forKey: .archives)
        try c.encodeIfPresent(releases, forKey: .releases)
    }
}

struct UpdateInfo: Equatable {
    let version: String
    let tag: String
    let publishedAt: String?
    let downloadURL: URL
    let downloadSize: Int?
    let sha256: String
    let releaseURL: URL?
    let notes: String?
    let releases: [UpdateManifest.ReleaseEntry]

    init(
        version: String,
        tag: String,
        publishedAt: String? = nil,
        downloadURL: URL,
        downloadSize: Int? = nil,
        sha256: String,
        releaseURL: URL? = nil,
        notes: String? = nil,
        releases: [UpdateManifest.ReleaseEntry] = []
    ) {
        self.version = version
        self.tag = tag
        self.publishedAt = publishedAt
        self.downloadURL = downloadURL
        self.downloadSize = downloadSize
        self.sha256 = sha256
        self.releaseURL = releaseURL
        self.notes = notes
        self.releases = releases
    }

    func pendingReleases(currentVersion: String) -> [UpdateManifest.ReleaseEntry] {
        UpdatePolicy.pendingReleases(
            latestVersion: version,
            latestTag: tag,
            latestPublishedAt: publishedAt,
            latestNotes: notes,
            latestReleaseURL: releaseURL?.absoluteString,
            releases: releases,
            currentVersion: currentVersion
        )
    }
}

enum UpdateState: Equatable {
    case idle
    case checking
    case upToDate(checkedAt: Date)
    case available(UpdateInfo)
    case downloading(UpdateInfo, progress: Double)
    case verifying(UpdateInfo)
    case installing(UpdateInfo)
    case error(String)

    var availableUpdate: UpdateInfo? {
        switch self {
        case .available(let info), .downloading(let info, _), .verifying(let info), .installing(let info):
            return info
        default:
            return nil
        }
    }

    var isBusy: Bool {
        switch self {
        case .checking, .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }

    var isInstalling: Bool {
        switch self {
        case .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }
}

enum UpdatePolicy {
    static var currentArch: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "amd64"
        #endif
    }

    static func isNewerVersion(remote: String, current: String) -> Bool {
        guard let r = SemVer(remote), let c = SemVer(current) else { return false }
        return r > c
    }

    /// Returns all pending releases where `currentVersion < entry.version <= latestVersion`,
    /// deduplicated by semantic version and sorted descending (latest version first).
    /// Falls back to a single synthesized entry when `releases` is empty (legacy manifest).
    static func pendingReleases(
        latestVersion: String,
        latestTag: String,
        latestPublishedAt: String?,
        latestNotes: String?,
        latestReleaseURL: String?,
        releases: [UpdateManifest.ReleaseEntry]?,
        currentVersion: String
    ) -> [UpdateManifest.ReleaseEntry] {
        guard isNewerVersion(remote: latestVersion, current: currentVersion) else { return [] }

        if let list = releases, !list.isEmpty {
            var seen = Set<SemVer>()
            let filtered = list.filter { entry in
                guard let parsed = SemVer(entry.version) else { return false }
                guard isNewerVersion(remote: entry.version, current: currentVersion),
                      !isNewerVersion(remote: entry.version, current: latestVersion)
                else { return false }
                return seen.insert(parsed).inserted
            }
            if !filtered.isEmpty {
                return filtered.sorted { isNewerVersion(remote: $0.version, current: $1.version) }
            }
        }

        return [
            UpdateManifest.ReleaseEntry(
                version: latestVersion,
                tag: latestTag,
                publishedAt: latestPublishedAt,
                kind: nil,
                notes: latestNotes,
                releaseURL: latestReleaseURL
            )
        ]
    }

    static func pendingReleases(from manifest: UpdateManifest, currentVersion: String) -> [UpdateManifest.ReleaseEntry] {
        pendingReleases(
            latestVersion: manifest.version,
            latestTag: manifest.tag,
            latestPublishedAt: manifest.publishedAt,
            latestNotes: manifest.notes,
            latestReleaseURL: manifest.releaseURL,
            releases: manifest.releases,
            currentVersion: currentVersion
        )
    }

    static func isTrustedDownloadURL(_ url: URL, allowCustomOverride: Bool = false) -> Bool {
        let scheme = url.scheme?.lowercased()
        if allowCustomOverride {
            return scheme == "https" || scheme == "http" || url.isFileURL
        }
        guard scheme == "https", let host = url.host?.lowercased() else {
            return false
        }
        return host == "github.com"
            || host == "objects.githubusercontent.com"
            || host == "release-assets.githubusercontent.com"
            || host.hasSuffix(".githubusercontent.com")
    }

    static func isValidSHA256Hex(_ hex: String) -> Bool {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 64 else { return false }
        return trimmed.allSatisfy { $0.isHexDigit }
    }

    static func computeSHA256(fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = handle.readData(ofLength: 65_536)
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - In-App Updater

@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    nonisolated static let defaultManifestURL = URL(string: "https://github.com/godruoyi/Kalo/releases/latest/download/latest.json")!
    nonisolated static let defaultGitHubReleasesAPIURL = URL(string: "https://api.github.com/repos/godruoyi/Kalo/releases?per_page=30")!

    @Published private(set) var state: UpdateState = .idle
    /// Latest installation error kept inline without clearing the available `UpdateInfo`,
    /// so the Update Window stays open and lets the user retry or download manually.
    @Published private(set) var installError: String?

    private var lastCheckDate: Date?
    private var activeTask: Task<Void, Never>?

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.1"
    }

    var currentBundleID: String {
        Bundle.main.bundleIdentifier ?? "com.godruoyi.kalo"
    }

    private var customOverrideURL: URL? {
        guard let raw = ProcessInfo.processInfo.environment["KALO_UPDATE_URL"], !raw.isEmpty else {
            return nil
        }
        return URL(string: raw)
    }

    private var manifestURL: URL {
        customOverrideURL ?? Self.defaultManifestURL
    }

    /// Throttled silent check invoked on app startup and popover open.
    func checkIfDue(minInterval: TimeInterval = 60) {
        guard Settings.shared.autoCheckUpdates else { return }
        guard !state.isBusy else { return }
        if case .available = state { return }
        if let last = lastCheckDate, Date().timeIntervalSince(last) < minInterval {
            return
        }
        checkNow(silent: true, openWindowIfAvailable: false)
    }

    /// Manually or silently check the release manifest for a newer version.
    /// When `openWindowIfAvailable` is true, opens the Update Window automatically if a newer version is found.
    func checkNow(silent: Bool = false, openWindowIfAvailable: Bool = false) {
        if state.isInstalling {
            if openWindowIfAvailable, let info = state.availableUpdate {
                UpdateWindowController.shared.show(info)
            }
            return
        }
        guard !state.isBusy else { return }
        lastCheckDate = Date()

        let previousState = state
        if !silent {
            installError = nil
            state = .checking
        }

        let url = manifestURL
        let allowOverride = customOverrideURL != nil
        let installedVersion = currentVersion
        let arch = UpdatePolicy.currentArch

        activeTask?.cancel()
        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
                request.setValue("Kalo/\(installedVersion)", forHTTPHeaderField: "User-Agent")

                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw UpdateError.httpStatus(http.statusCode)
                }

                let manifest = try JSONDecoder().decode(UpdateManifest.self, from: data)
                guard UpdatePolicy.isNewerVersion(remote: manifest.version, current: installedVersion) else {
                    self.installError = nil
                    self.state = .upToDate(checkedAt: Date())
                    return
                }

                guard let archive = manifest.archives[arch],
                      let downloadURL = URL(string: archive.url),
                      UpdatePolicy.isTrustedDownloadURL(downloadURL, allowCustomOverride: allowOverride),
                      UpdatePolicy.isValidSHA256Hex(archive.sha256)
                else {
                    throw UpdateError.invalidManifest
                }

                // Best-effort enrichment for legacy manifests that do not carry `releases` or `notes`.
                var resolvedReleases = manifest.releases ?? []
                let trimmedNotes = (manifest.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if resolvedReleases.isEmpty && trimmedNotes.isEmpty && !allowOverride {
                    resolvedReleases = await Self.fetchGitHubReleasesFallback(installedVersion: installedVersion)
                }

                let releaseURL = manifest.releaseURL.flatMap(URL.init(string:))
                let resolvedTopNotes: String? = !trimmedNotes.isEmpty
                    ? trimmedNotes
                    : resolvedReleases.first(where: { $0.tag == manifest.tag || $0.version == manifest.version })?.notes

                let info = UpdateInfo(
                    version: manifest.version,
                    tag: manifest.tag,
                    publishedAt: manifest.publishedAt,
                    downloadURL: downloadURL,
                    downloadSize: archive.size,
                    sha256: archive.sha256.lowercased(),
                    releaseURL: releaseURL,
                    notes: resolvedTopNotes,
                    releases: resolvedReleases
                )
                Log.info("Update available: v\(info.version) (current: v\(installedVersion))")
                self.installError = nil
                self.state = .available(info)
                if openWindowIfAvailable {
                    UpdateWindowController.shared.show(info)
                }
            } catch is CancellationError {
                if !silent { self.state = previousState }
            } catch {
                Log.error("Update check failed: \(error.localizedDescription)")
                if silent {
                    self.state = previousState
                } else {
                    self.state = .error(error.localizedDescription)
                }
            }
        }
    }

    /// Downloads, verifies (SHA-256 + code signature + Team ID + Gatekeeper + anti-downgrade),
    /// atomically swaps the running `.app` bundle, and relaunches Kalo.
    func installAvailableUpdate() {
        guard case .available(let info) = state else { return }

        let targetAppURL = Bundle.main.bundleURL.standardizedFileURL
        guard targetAppURL.pathExtension == "app" else {
            installError = L.t("Updates can only be installed when running from a packaged Kalo.app bundle.")
            return
        }

        let parentDir = targetAppURL.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parentDir.path) else {
            installError = L.t("Cannot update Kalo in this read-only location. Move Kalo.app to Applications first.")
            return
        }

        let expectedBundleID = currentBundleID
        let installedVersion = currentVersion

        installError = nil
        state = .downloading(info, progress: 0)
        activeTask?.cancel()
        activeTask = Task { [weak self] in
            guard let self else { return }
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("kalo-update-\(UUID().uuidString)", isDirectory: true)
            let zipURL = tempDir.appendingPathComponent("update.zip")
            let extractDir = tempDir.appendingPathComponent("extracted", isDirectory: true)

            do {
                try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

                // 1. Stream archive to disk while computing SHA-256 incrementally.
                var request = URLRequest(url: info.downloadURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 120)
                request.setValue("Kalo/\(installedVersion)", forHTTPHeaderField: "User-Agent")

                let (bytes, response) = try await URLSession.shared.bytes(for: request)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw UpdateError.httpStatus(http.statusCode)
                }

                let expectedBytes = response.expectedContentLength > 0
                    ? response.expectedContentLength
                    : Int64(info.downloadSize ?? 0)
                FileManager.default.createFile(atPath: zipURL.path, contents: nil)
                let handle = try FileHandle(forWritingTo: zipURL)
                var hasher = SHA256()
                var buffer = Data()
                buffer.reserveCapacity(65_536)
                var receivedBytes: Int64 = 0
                var lastReportedProgress: Double = 0

                do {
                    for try await byte in bytes {
                        buffer.append(byte)
                        if buffer.count >= 65_536 {
                            try handle.write(contentsOf: buffer)
                            hasher.update(data: buffer)
                            receivedBytes += Int64(buffer.count)
                            buffer.removeAll(keepingCapacity: true)
                            if expectedBytes > 0 {
                                let progress = min(Double(receivedBytes) / Double(expectedBytes), 1.0)
                                if progress - lastReportedProgress >= 0.02 || progress >= 1.0 {
                                    lastReportedProgress = progress
                                    self.state = .downloading(info, progress: progress)
                                }
                            }
                        }
                    }
                    if !buffer.isEmpty {
                        try handle.write(contentsOf: buffer)
                        hasher.update(data: buffer)
                        receivedBytes += Int64(buffer.count)
                    }
                    try handle.close()
                } catch {
                    try? handle.close()
                    throw error
                }

                // 2. Verify SHA-256 checksum.
                self.state = .verifying(info)
                let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
                guard digest.lowercased() == info.sha256.lowercased() else {
                    throw UpdateError.checksumMismatch
                }

                // 3. Unpack and verify bundle metadata, code signature, Team ID, and Gatekeeper off-main.
                let newAppURL = try await Task.detached(priority: .userInitiated) {
                    try Self.unpackAndVerify(
                        zipURL: zipURL,
                        extractDir: extractDir,
                        currentAppURL: targetAppURL,
                        expectedBundleID: expectedBundleID,
                        installedVersion: installedVersion
                    )
                }.value

                // 4. Launch detached atomic swapper with rollback, then terminate current instance.
                self.state = .installing(info)
                Log.info("Verified update v\(info.version); launching atomic installer")
                try Self.launchAtomicSwapAndRelaunch(
                    oldPID: ProcessInfo.processInfo.processIdentifier,
                    targetAppURL: targetAppURL,
                    newAppURL: newAppURL,
                    tempDir: tempDir
                )
                NSApp.terminate(nil)
            } catch is CancellationError {
                try? FileManager.default.removeItem(at: tempDir)
                self.state = .available(info)
            } catch {
                try? FileManager.default.removeItem(at: tempDir)
                Log.error("Update installation failed: \(error.localizedDescription)")
                self.installError = error.localizedDescription
                self.state = .available(info)
            }
        }
    }

    // MARK: - GitHub Releases Fallback

    private struct GitHubReleaseDTO: Decodable {
        let tag_name: String
        let body: String?
        let published_at: String?
        let html_url: String?
        let draft: Bool?
        let prerelease: Bool?
    }

    nonisolated private static func fetchGitHubReleasesFallback(installedVersion: String) async -> [UpdateManifest.ReleaseEntry] {
        var request = URLRequest(
            url: defaultGitHubReleasesAPIURL,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 8
        )
        request.setValue("Kalo/\(installedVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return []
            }
            let items = try JSONDecoder().decode([GitHubReleaseDTO].self, from: data)
            return items.compactMap { item in
                guard item.draft != true, item.prerelease != true else { return nil }
                guard let parsed = SemVer(item.tag_name) else { return nil }
                let trimmedBody = (item.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return UpdateManifest.ReleaseEntry(
                    version: parsed.description,
                    tag: item.tag_name,
                    publishedAt: item.published_at,
                    kind: nil,
                    notes: trimmedBody.isEmpty ? nil : trimmedBody,
                    releaseURL: item.html_url
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Verification & Atomic Install Helpers

    nonisolated private static func unpackAndVerify(
        zipURL: URL,
        extractDir: URL,
        currentAppURL: URL,
        expectedBundleID: String,
        installedVersion: String
    ) throws -> URL {
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

        let unzip = try runProcess("/usr/bin/ditto", arguments: ["-x", "-k", zipURL.path, extractDir.path])
        guard unzip.exitCode == 0 else {
            throw UpdateError.extractFailed(unzip.stderr)
        }

        let candidateApp = extractDir.appendingPathComponent("Kalo.app")
        guard FileManager.default.fileExists(atPath: candidateApp.path) else {
            throw UpdateError.missingAppBundle
        }

        // Verify Bundle ID and anti-downgrade version from Info.plist.
        let plistURL = candidateApp.appendingPathComponent("Contents/Info.plist")
        guard let plistData = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let bundleID = plist["CFBundleIdentifier"] as? String,
              let newVersion = plist["CFBundleShortVersionString"] as? String
        else {
            throw UpdateError.invalidBundleMetadata
        }

        guard bundleID == expectedBundleID else {
            throw UpdateError.bundleIDMismatch(expected: expectedBundleID, actual: bundleID)
        }

        guard UpdatePolicy.isNewerVersion(remote: newVersion, current: installedVersion) else {
            throw UpdateError.downgradeRejected(newVersion: newVersion, currentVersion: installedVersion)
        }

        // Verify code signature integrity.
        let verify = try runProcess("/usr/bin/codesign", arguments: ["--verify", "--deep", "--strict", candidateApp.path])
        guard verify.exitCode == 0 else {
            throw UpdateError.signatureInvalid(verify.stderr)
        }

        // Enforce matching Apple Team ID and Gatekeeper assessment when running a Developer ID signed build.
        let currentTeam = extractTeamIdentifier(for: currentAppURL)
        let newTeam = extractTeamIdentifier(for: candidateApp)
        if let currentTeam, !currentTeam.isEmpty {
            guard newTeam == currentTeam else {
                throw UpdateError.teamIDMismatch(expected: currentTeam, actual: newTeam ?? "none")
            }
            let spctl = try runProcess("/usr/sbin/spctl", arguments: ["--assess", "--type", "execute", candidateApp.path])
            guard spctl.exitCode == 0 else {
                throw UpdateError.gatekeeperRejected(spctl.stderr)
            }
        }

        return candidateApp
    }

    nonisolated private static func extractTeamIdentifier(for appURL: URL) -> String? {
        guard let res = try? runProcess("/usr/bin/codesign", arguments: ["-dvvv", appURL.path]) else {
            return nil
        }
        let combined = res.stdout + "\n" + res.stderr
        for line in combined.split(separator: "\n") {
            if line.hasPrefix("TeamIdentifier=") {
                let value = String(line.dropFirst("TeamIdentifier=".count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if value.isEmpty || value == "not set" {
                    return nil
                }
                return value
            }
        }
        return nil
    }

    nonisolated private static func launchAtomicSwapAndRelaunch(
        oldPID: Int32,
        targetAppURL: URL,
        newAppURL: URL,
        tempDir: URL
    ) throws {
        let scriptURL = tempDir.appendingPathComponent("apply-update.sh")
        let script = """
        #!/bin/sh
        set -eu
        OLD_PID="$1"
        TARGET_APP="$2"
        NEW_APP="$3"
        TEMP_DIR="$4"
        BACKUP_APP="${TARGET_APP}.backup.${OLD_PID}"

        # Wait up to 15 seconds for the running Kalo instance to exit cleanly.
        i=0
        while kill -0 "$OLD_PID" 2>/dev/null && [ "$i" -lt 150 ]; do
          sleep 0.1
          i=$((i + 1))
        done

        # Atomic backup -> replace, with automatic rollback on failure.
        rm -rf "$BACKUP_APP"
        mv "$TARGET_APP" "$BACKUP_APP"

        if /usr/bin/ditto "$NEW_APP" "$TARGET_APP"; then
          /usr/bin/xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true
          rm -rf "$BACKUP_APP"
        else
          rm -rf "$TARGET_APP"
          mv "$BACKUP_APP" "$TARGET_APP"
        fi

        /usr/bin/open -n "$TARGET_APP"
        rm -rf "$TEMP_DIR"
        """
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = [scriptURL.path, "\(oldPID)", targetAppURL.path, newAppURL.path, tempDir.path]
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
    }

    private struct ProcessResult {
        let exitCode: Int32
        let stdout: String
        let stderr: String
    }

    nonisolated private static func runProcess(_ executablePath: String, arguments: [String]) throws -> ProcessResult {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executablePath)
        proc.arguments = arguments

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        try proc.run()
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        return ProcessResult(
            exitCode: proc.terminationStatus,
            stdout: String(data: outData, encoding: .utf8) ?? "",
            stderr: String(data: errData, encoding: .utf8) ?? ""
        )
    }
}

enum UpdateError: LocalizedError {
    case httpStatus(Int)
    case invalidManifest
    case checksumMismatch
    case extractFailed(String)
    case missingAppBundle
    case invalidBundleMetadata
    case bundleIDMismatch(expected: String, actual: String)
    case downgradeRejected(newVersion: String, currentVersion: String)
    case signatureInvalid(String)
    case teamIDMismatch(expected: String, actual: String)
    case gatekeeperRejected(String)

    var errorDescription: String? {
        switch self {
        case .httpStatus(let code):
            return L.f("Update server returned HTTP %d.", code)
        case .invalidManifest:
            return L.t("Update metadata is invalid or missing an archive for this Mac.")
        case .checksumMismatch:
            return L.t("Downloaded update failed SHA-256 verification.")
        case .extractFailed:
            return L.t("Failed to extract the downloaded update archive.")
        case .missingAppBundle:
            return L.t("Downloaded archive does not contain Kalo.app.")
        case .invalidBundleMetadata:
            return L.t("Downloaded app bundle is missing required version metadata.")
        case .bundleIDMismatch:
            return L.t("Downloaded app bundle identifier does not match Kalo.")
        case .downgradeRejected:
            return L.t("Downloaded version is not newer than the currently installed version.")
        case .signatureInvalid:
            return L.t("Downloaded app failed code signature verification.")
        case .teamIDMismatch:
            return L.t("Downloaded app was signed by a different Developer Team.")
        case .gatekeeperRejected:
            return L.t("Downloaded app did not pass macOS Gatekeeper verification.")
        }
    }
}
