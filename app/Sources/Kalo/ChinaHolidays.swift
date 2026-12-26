import Combine
import Foundation

/// One entry from the mainland China statutory holiday feed.
struct HolidayDay: Codable, Equatable, Sendable {
    let name: String
    /// ISO Gregorian date, e.g. "2025-01-01".
    let date: String
    /// `true` for a public holiday, `false` for an adjusted workday (调休上班).
    let isOffDay: Bool
}

struct HolidayYearData: Codable, Equatable, Sendable {
    let year: Int
    let days: [HolidayDay]
}

/// Pure parsing / merging helpers, kept free of actor isolation so they can be unit tested.
enum HolidayData {
    /// Mainland China statutory holiday feed. jsDelivr is tried first because
    /// `raw.githubusercontent.com` can be slow or blocked on some networks.
    static let sourceURLTemplates: [String] = [
        "https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/%d.json",
        "https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/%d.json",
    ]

    static func parse(_ data: Data) throws -> HolidayYearData {
        try JSONDecoder().decode(HolidayYearData.self, from: data)
    }

    static func merge(_ yearData: HolidayYearData, into dict: inout [String: HolidayDay]) {
        let prefix = "\(yearData.year)-"
        for key in dict.keys where key.hasPrefix(prefix) {
            dict.removeValue(forKey: key)
        }
        for day in yearData.days {
            dict[day.date] = day
        }
    }

    /// Maps Mainland China holiday-cn JSON names to canonical IDs for cross-region deduplication.
    static func canonicalID(forChineseName name: String) -> String {
        switch name {
        case "元旦": return "new_year"
        case "春节": return "lunar_new_year"
        case "清明节": return "qingming"
        case "劳动节": return "labour_day"
        case "端午节": return "dragon_boat"
        case "中秋节": return "mid_autumn"
        case "国庆节": return "cn_national_day"
        default: return "cn_\(name)"
        }
    }

    /// Translates Mainland China holiday-cn JSON names to the active UI language.
    static func localizedName(forChineseName name: String, language: String) -> String {
        guard language != "zh-Hans" else { return name }
        switch name {
        case "元旦": return "New Year's Day"
        case "春节": return "Spring Festival"
        case "清明节": return "Qingming Festival"
        case "劳动节": return "Labor Day"
        case "端午节": return "Dragon Boat Festival"
        case "中秋节": return "Mid-Autumn Festival"
        case "国庆节": return "National Day"
        default: return name
        }
    }

    /// Compact grid label for Mainland China holiday-cn JSON names.
    static func localizedShortName(forChineseName name: String, language: String) -> String {
        if language == "zh-Hans" {
            switch name {
            case "清明节": return "清明"
            case "劳动节": return "劳动节"
            case "端午节": return "端午"
            case "中秋节": return "中秋"
            case "国庆节": return "国庆"
            default: return name
            }
        }
        switch name {
        case "元旦": return "New Year"
        case "春节": return "Lunar NY"
        case "清明节": return "Qingming"
        case "劳动节": return "Labor Day"
        case "端午节": return "Dragon B"
        case "中秋节": return "Mid-Aut"
        case "国庆节": return "National"
        default: return name
        }
    }
}

/// Mainland China statutory holiday store.
///
/// Data comes from the community-maintained `NateScarlet/holiday-cn` repository (MIT), which
/// automatically tracks the State Council announcements (including adjusted workdays). Kalo does
/// not ship or maintain a holiday table: it downloads each year's JSON, caches it on disk, and
/// refreshes it in the background.
///
/// jsDelivr is tried first because `raw.githubusercontent.com` can be slow or blocked on some
/// networks; the GitHub raw URL is the fallback.
@MainActor
final class HolidayStore: ObservableObject {
    static let shared = HolidayStore()

    @Published private(set) var holidaysByDate: [String: HolidayDay] = [:]
    @Published private(set) var loadedYears: Set<Int> = []

    private let cacheDirectory: URL
    private let session: URLSession
    private let maxCacheAge: TimeInterval = 24 * 60 * 60
    private let retryInterval: TimeInterval = 10 * 60
    private var inFlightYears: Set<Int> = []
    private var lastAttempt: [Int: Date] = [:]

    init(session: URLSession = .shared, cacheDirectory: URL? = nil) {
        self.session = session
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else {
            let base =
                FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
                .first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                    "Library/Application Support")
            self.cacheDirectory = base.appendingPathComponent("Kalo/holidays", isDirectory: true)
        }
    }

    // MARK: - Public API

    func refreshIfNeeded(calendar: Calendar = Calendar(identifier: .gregorian)) {
        let year = calendar.component(.year, from: Date())
        refresh(years: [year, year + 1])
    }

    func ensureYears(containing date: Date, calendar: Calendar) {
        let year = calendar.component(.year, from: date)
        refresh(years: [year, year + 1])
    }

    func holiday(for date: Date, calendar: Calendar) -> HolidayDay? {
        CalendarAnnotations.holiday(for: date, calendar: calendar, holidaysByDate: holidaysByDate)
    }

    func refresh(years: [Int]) {
        for year in Set(years).sorted()
        where year >= ChineseCalendar.minYear && year <= ChineseCalendar.maxYear {
            if loadedYears.contains(year) || inFlightYears.contains(year) { continue }
            if let last = lastAttempt[year], Date().timeIntervalSince(last) < retryInterval {
                continue
            }

            if let cached = loadCachedYear(year, maxAge: maxCacheAge) {
                apply(cached)
                continue
            }
            // Show stale cache immediately, then refresh in the background.
            if let stale = loadCachedYear(year, maxAge: nil) {
                apply(stale)
            }
            lastAttempt[year] = Date()
            fetch(year: year)
        }
    }

    // MARK: - Cache

    private func cacheURL(for year: Int) -> URL {
        cacheDirectory.appendingPathComponent("\(year).json")
    }

    private func loadCachedYear(_ year: Int, maxAge: TimeInterval?) -> HolidayYearData? {
        let url = cacheURL(for: year)
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let maxAge {
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            if let modified = attrs?[.modificationDate] as? Date,
                Date().timeIntervalSince(modified) > maxAge
            {
                return nil
            }
        }
        return try? HolidayData.parse(data)
    }

    private func save(_ data: Data, for year: Int) {
        do {
            try FileManager.default.createDirectory(
                at: cacheDirectory, withIntermediateDirectories: true)
            try data.write(to: cacheURL(for: year), options: .atomic)
        } catch {
            Log.error("Failed to cache holiday data for \(year): \(error.localizedDescription)")
        }
    }

    // MARK: - Networking

    private func fetch(year: Int) {
        inFlightYears.insert(year)
        Task { [weak self] in
            guard let self else { return }
            let data = await self.download(year: year)
            self.inFlightYears.remove(year)
            guard let data else {
                Log.error("Unable to fetch holiday data for \(year) from any source")
                return
            }
            guard let parsed = try? HolidayData.parse(data) else {
                Log.error("Failed to parse holiday data for \(year)")
                return
            }
            self.save(data, for: year)
            self.apply(parsed)
        }
    }

    private func download(year: Int) async -> Data? {
        for template in HolidayData.sourceURLTemplates {
            guard let url = URL(string: String(format: template, year)) else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let version =
                Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
            request.setValue("Kalo/\(version) (macOS)", forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await session.data(for: request)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    Log.error(
                        "Holiday source returned HTTP \(http.statusCode) for \(year): \(url.absoluteString)"
                    )
                    continue
                }
                return data
            } catch {
                Log.error(
                    "Holiday source failed for \(year) (\(url.absoluteString)): \(error.localizedDescription)"
                )
            }
        }
        return nil
    }

    // MARK: - Applying

    func apply(_ data: HolidayYearData) {
        var updated = holidaysByDate
        HolidayData.merge(data, into: &updated)
        holidaysByDate = updated
        loadedYears.insert(data.year)
    }
}
