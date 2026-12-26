import Foundation

/// Supported countries and regions with curated popular public holidays and traditional festivals.
enum HolidayRegion: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    // East Asia
    case cn = "CN"
    case hk = "HK"
    case tw = "TW"
    case jp = "JP"
    case kr = "KR"
    // Southeast Asia
    case sg = "SG"
    case th = "TH"
    case vn = "VN"
    // Americas
    case us = "US"
    case ca = "CA"
    case mx = "MX"
    case br = "BR"
    // Europe
    case gb = "GB"
    case de = "DE"
    case fr = "FR"
    case it = "IT"
    // Oceania, South Asia & Middle East
    case au = "AU"
    case `in` = "IN"
    case ae = "AE"

    var id: String { rawValue }
    var code: String { rawValue }

    /// Emoji flag when reliably rendered on all macOS regions; `nil` for regions whose flag glyph
    /// is intentionally omitted by Apple's emoji font on some system locales (rendered as an ISO badge).
    var flagEmoji: String? {
        switch self {
        case .cn: return "🇨🇳"
        case .hk: return "🇭🇰"
        case .tw: return nil
        case .jp: return "🇯🇵"
        case .kr: return "🇰🇷"
        case .sg: return "🇸🇬"
        case .th: return "🇹🇭"
        case .vn: return "🇻🇳"
        case .us: return "🇺🇸"
        case .ca: return "🇨🇦"
        case .mx: return "🇲🇽"
        case .br: return "🇧🇷"
        case .gb: return "🇬🇧"
        case .de: return "🇩🇪"
        case .fr: return "🇫🇷"
        case .it: return "🇮🇹"
        case .au: return "🇦🇺"
        case .in: return "🇮🇳"
        case .ae: return "🇦🇪"
        }
    }

    var flag: String {
        flagEmoji ?? code
    }

    var nameKey: String {
        switch self {
        case .cn: return "China (Mainland)"
        case .hk: return "Hong Kong"
        case .tw: return "Taiwan"
        case .jp: return "Japan"
        case .kr: return "South Korea"
        case .sg: return "Singapore"
        case .th: return "Thailand"
        case .vn: return "Vietnam"
        case .us: return "United States"
        case .ca: return "Canada"
        case .mx: return "Mexico"
        case .br: return "Brazil"
        case .gb: return "United Kingdom"
        case .de: return "Germany"
        case .fr: return "France"
        case .it: return "Italy"
        case .au: return "Australia"
        case .in: return "India"
        case .ae: return "United Arab Emirates"
        }
    }

    var summaryKey: String {
        switch self {
        case .cn: return "Public holidays, adjusted workdays & lunar festivals"
        case .hk: return "Public holidays, lunar festivals & Easter"
        case .tw: return "National holidays & traditional lunar festivals"
        case .jp: return "National holidays, equinoxes & seasonal festivals"
        case .kr: return "Public holidays, Seollal & Chuseok"
        case .sg: return "Chinese, Malay, Indian & Western holidays"
        case .th: return "National holidays, Songkran & Loy Krathong"
        case .vn: return "Public holidays & Tet lunar celebrations"
        case .us: return "Federal holidays & popular observances"
        case .ca: return "Statutory holidays & popular observances"
        case .mx: return "National holidays & Day of the Dead"
        case .br: return "National holidays & Carnival"
        case .gb: return "Bank holidays, Easter & Boxing Day"
        case .de: return "National holidays & Easter observances"
        case .fr: return "National holidays & Bastille Day"
        case .it: return "National holidays & traditional feasts"
        case .au: return "National holidays & ANZAC Day"
        case .in: return "National holidays, Diwali & Holi"
        case .ae: return "National holidays, Eid al-Fitr & Eid al-Adha"
        }
    }

    func localizedName(language: String) -> String {
        L.t(nameKey, language: language)
    }

    /// Infer a default region from a system locale region identifier (e.g. "CN", "US", "JP").
    static func fromLocale(_ locale: Locale = .current) -> HolidayRegion? {
        let regionCode = locale.region?.identifier.uppercased() ?? ""
        if regionCode == "UK" { return .gb }
        return HolidayRegion(rawValue: regionCode)
    }

    /// Map an IANA time zone identifier (from World Clocks) to a supported HolidayRegion.
    static func fromTimeZoneIdentifier(_ id: String) -> HolidayRegion? {
        if let exact = exactTimeZoneMap[id] { return exact }
        if id.hasPrefix("America/Argentina") || id.hasPrefix("America/Bogota") { return nil }
        if id.hasPrefix("Australia/") { return .au }
        if id.hasPrefix("Brazil/") { return .br }
        if id.hasPrefix("Canada/") { return .ca }
        if id.hasPrefix("Mexico/") { return .mx }
        if id.hasPrefix("US/") { return .us }
        return nil
    }

    private static let exactTimeZoneMap: [String: HolidayRegion] = [
        // China, HK, TW
        "Asia/Shanghai": .cn,
        "Asia/Chongqing": .cn,
        "Asia/Harbin": .cn,
        "Asia/Urumqi": .cn,
        "Asia/Hong_Kong": .hk,
        "Asia/Taipei": .tw,
        // East & Southeast Asia
        "Asia/Tokyo": .jp,
        "Asia/Seoul": .kr,
        "Asia/Singapore": .sg,
        "Asia/Bangkok": .th,
        "Asia/Ho_Chi_Minh": .vn,
        "Asia/Saigon": .vn,
        // South Asia & Middle East
        "Asia/Kolkata": .in,
        "Asia/Calcutta": .in,
        "Asia/Dubai": .ae,
        // United States
        "America/New_York": .us,
        "America/Chicago": .us,
        "America/Denver": .us,
        "America/Los_Angeles": .us,
        "America/Phoenix": .us,
        "America/Anchorage": .us,
        "America/Detroit": .us,
        "America/Indiana/Indianapolis": .us,
        "Pacific/Honolulu": .us,
        // Canada
        "America/Toronto": .ca,
        "America/Vancouver": .ca,
        "America/Montreal": .ca,
        "America/Edmonton": .ca,
        "America/Winnipeg": .ca,
        "America/Halifax": .ca,
        "America/St_Johns": .ca,
        // Mexico & Brazil
        "America/Mexico_City": .mx,
        "America/Monterrey": .mx,
        "America/Cancun": .mx,
        "America/Tijuana": .mx,
        "America/Sao_Paulo": .br,
        "America/Fortaleza": .br,
        "America/Manaus": .br,
        // Europe
        "Europe/London": .gb,
        "Europe/Belfast": .gb,
        "Europe/Berlin": .de,
        "Europe/Busingen": .de,
        "Europe/Paris": .fr,
        "Europe/Rome": .it,
    ]
}

/// User-defined recurring annual holiday (solar or Chinese lunar).
struct CustomHoliday: Identifiable, Codable, Equatable, Hashable, Sendable {
    enum CalendarKind: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
        case solar
        case lunar

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .solar: return "Gregorian"
            case .lunar: return "Lunar"
            }
        }
    }

    var id: UUID = UUID()
    var name: String
    var month: Int
    var day: Int
    var calendarKind: CalendarKind = .solar
    var isOffDay: Bool = false

    var shortName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 8 { return trimmed }
        return String(trimmed.prefix(7)) + "…"
    }

    var formattedDate: String {
        switch calendarKind {
        case .solar:
            return String(format: "%02d-%02d", month, day)
        case .lunar:
            let m = max(1, min(12, month))
            let d = max(1, min(30, day))
            return ChineseCalendarData.lunarMonthNames[m - 1]
                + ChineseCalendarData.lunarDayNames[d - 1]
        }
    }
}

/// Controls whether regional/traditional holiday names use each country's native language or
/// follow Kalo's active interface language.
enum HolidayNameStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case native
    case appLanguage

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .native: return "Native"
        case .appLanguage: return "App Language"
        }
    }
}

/// Classification of a holiday occurrence.
enum HolidayCategory: Equatable, Hashable, Sendable {
    /// Official public / national / federal day off.
    case statutory
    /// Popular traditional / cultural festival (not necessarily a day off).
    case traditional
    /// Mainland China adjusted workday (working weekend for holiday bridging).
    case adjustedWorkday
    /// User-configured recurring custom holiday / anniversary.
    case custom
}

/// A single deduplicated holiday ready to display in the month grid, tooltip, or holiday strip.
struct ResolvedDayHoliday: Equatable, Hashable, Identifiable, Sendable {
    let id: String
    /// Shared identifier used to merge identical holidays across regions (e.g. "christmas").
    let canonicalID: String
    /// Full localized display name (for selected-day strip and tooltips).
    let name: String
    /// Ultra-compact localized label tailored for the ~40px month-grid cell.
    let shortName: String
    let category: HolidayCategory
    /// Ordered list of enabled regions observing this holiday (empty for custom holidays).
    let regions: [HolidayRegion]
    /// Whether this holiday belongs to the user's primary (first-ordered) region.
    let isPrimaryRegion: Bool
    /// Whether this is an official off-day in the user's primary region.
    let isOffDayInPrimary: Bool
    /// Whether this is an official off-day in at least one enabled region.
    let isOffDay: Bool

    var flagPrefix: String {
        if regions.isEmpty { return "★" }
        return regions.map(\.flag).joined()
    }
}

// MARK: - Rule Primitives

enum ObservedRule: Equatable, Sendable {
    case none
    /// If Sunday, statutory holiday shifts to Monday (Japan / Singapore / Hong Kong style).
    case sundayToMonday
    /// If Saturday or Sunday, statutory holiday shifts to Monday (UK / Australia / Canada style).
    case weekendToMonday
}

enum HolidayRule: Equatable, Sendable {
    /// Fixed Gregorian month (1...12) and day (1...31).
    case fixed(month: Int, day: Int, observed: ObservedRule = .none)
    /// Nth weekday of a Gregorian month (weekday: 1=Sun ... 7=Sat, nth: 1...5).
    case nthWeekday(month: Int, weekday: Int, nth: Int)
    /// Last occurrence of a weekday in a Gregorian month (weekday: 1=Sun ... 7=Sat).
    case lastWeekday(month: Int, weekday: Int)
    /// The last occurrence of `weekday` strictly before `month/day` (e.g. Canada Victoria Day).
    case weekdayBefore(month: Int, day: Int, weekday: Int)
    /// Offset in days from Western (Gregorian) Easter Sunday (e.g. Good Friday = -2, Carnival = -47).
    case easterOffset(days: Int)
    /// Chinese lunisolar date (reuses Kalo's embedded 1900...2100 table).
    case chineseLunar(month: Int, day: Int, isEve: Bool = false)
    /// One of the 24 solar terms (0-based index into `ChineseCalendarData.solarTermNames`, starting at Minor Cold).
    /// Key indices: 5 = Vernal Equinox, 6 = Qingming, 17 = Autumnal Equinox.
    case solarTerm(index: Int, observed: ObservedRule = .none)
    /// Precomputed year -> (month, day) lookup for Hindu/Islamic/Thai lunar festivals.
    case dateTable([Int: (Int, Int)])

    static func == (lhs: HolidayRule, rhs: HolidayRule) -> Bool {
        switch (lhs, rhs) {
        case (.fixed(let m1, let d1, let o1), .fixed(let m2, let d2, let o2)):
            return m1 == m2 && d1 == d2 && o1 == o2
        case (.nthWeekday(let m1, let w1, let n1), .nthWeekday(let m2, let w2, let n2)):
            return m1 == m2 && w1 == w2 && n1 == n2
        case (.lastWeekday(let m1, let w1), .lastWeekday(let m2, let w2)):
            return m1 == m2 && w1 == w2
        case (.weekdayBefore(let m1, let d1, let w1), .weekdayBefore(let m2, let d2, let w2)):
            return m1 == m2 && d1 == d2 && w1 == w2
        case (.easterOffset(let a), .easterOffset(let b)):
            return a == b
        case (.chineseLunar(let m1, let d1, let e1), .chineseLunar(let m2, let d2, let e2)):
            return m1 == m2 && d1 == d2 && e1 == e2
        case (.solarTerm(let i1, let o1), .solarTerm(let i2, let o2)):
            return i1 == i2 && o1 == o2
        case (.dateTable(let t1), .dateTable(let t2)):
            guard t1.count == t2.count else { return false }
            for (k, v1) in t1 {
                guard let v2 = t2[k], v1.0 == v2.0 && v1.1 == v2.1 else { return false }
            }
            return true
        default:
            return false
        }
    }
}

struct HolidayDefinition: Sendable {
    let canonicalID: String
    /// English full name (also the key into `Locales/ZH.swift`).
    let nameKey: String
    /// Compact English label for ~40px calendar cells (also the key into `Locales/ZH.swift`).
    let shortKey: String
    let category: HolidayCategory
    let rule: HolidayRule
}

struct RawHolidayOccurrence: Equatable, Sendable {
    let canonicalID: String
    let nameKey: String
    let shortKey: String
    let category: HolidayCategory
    let region: HolidayRegion
    let isObservedSubstitute: Bool
}

// MARK: - Easter Calculator (Meeus / Jones / Butcher Gregorian Algorithm)

enum EasterCalculator {
    /// Exact Western (Gregorian) Easter Sunday for any year >= 1583.
    static func easterSunday(year: Int) -> (month: Int, day: Int) {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = ((h + l - 7 * m + 114) % 31) + 1
        return (month, day)
    }
}

// MARK: - Multi-Country Holiday Engine

/// Pure, thread-safe, per-year cached global holiday engine.
enum WorldHolidayEngine {
    private static let lock = NSLock()
    private static var yearCache: [CacheKey: [String: [RawHolidayOccurrence]]] = [:]

    private struct CacheKey: Hashable {
        let year: Int
        let region: HolidayRegion
    }

    private static let utcGregorian: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    /// Returns all raw occurrences for a single `(year, region)` indexed by `"YYYY-MM-DD"`.
    static func occurrences(year: Int, region: HolidayRegion) -> [String: [RawHolidayOccurrence]] {
        let key = CacheKey(year: year, region: region)
        lock.lock()
        if let cached = yearCache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let computed = computeOccurrences(year: year, region: region)

        lock.lock()
        if yearCache.count > 256 {
            yearCache.removeAll(keepingCapacity: true)
        }
        yearCache[key] = computed
        lock.unlock()

        return computed
    }

    /// Resolves and deduplicates holidays on a specific Gregorian `(year, month, day)` across all
    /// enabled regions, optional Mainland China statutory override, and custom holidays.
    static func resolvedHolidays(
        year: Int,
        month: Int,
        day: Int,
        regions: [HolidayRegion],
        includeTraditional: Bool,
        chinaStatutoryByDate: [String: HolidayDay],
        customHolidays: [CustomHoliday],
        language: String,
        nameStyle: HolidayNameStyle = .native
    ) -> [ResolvedDayHoliday] {
        let key = CalendarAnnotations.dateKey(year: year, month: month, day: day)
        let primaryRegion = regions.first

        // Collect candidates in user region order so deduplication preserves primary naming.
        var mergedOrder: [String] = []
        var mergedMap: [String: MergedBucket] = [:]

        func appendCandidate(
            canonicalID: String,
            name: String,
            shortName: String,
            category: HolidayCategory,
            region: HolidayRegion?,
            isOffDay: Bool
        ) {
            let isPrimary = (region != nil && region == primaryRegion)
            if var existing = mergedMap[canonicalID] {
                if let region, !existing.regions.contains(region) {
                    existing.regions.append(region)
                }
                if isPrimary { existing.isPrimaryRegion = true }
                if isPrimary && isOffDay { existing.isOffDayInPrimary = true }
                if isOffDay { existing.isOffDay = true }
                if existing.category == .traditional && category == .statutory {
                    existing.category = .statutory
                }
                // Upgrade naming if this candidate comes from the primary region and the previous didn't.
                if isPrimary && !existing.namedFromPrimary {
                    existing.name = name
                    existing.shortName = shortName
                    existing.namedFromPrimary = true
                }
                mergedMap[canonicalID] = existing
            } else {
                mergedOrder.append(canonicalID)
                mergedMap[canonicalID] = MergedBucket(
                    canonicalID: canonicalID,
                    name: name,
                    shortName: shortName,
                    category: category,
                    regions: region.map { [$0] } ?? [],
                    isPrimaryRegion: isPrimary,
                    isOffDayInPrimary: isPrimary && isOffDay,
                    isOffDay: isOffDay,
                    namedFromPrimary: isPrimary
                )
            }
        }

        // 1. Evaluate enabled regions in order.
        for region in regions {
            let cnOverride = (region == .cn) ? chinaStatutoryByDate[key] : nil
            let dayRaw = occurrences(year: year, region: region)[key] ?? []

            // If Mainland China has an adjusted workday override, record it explicitly.
            if let cnOverride, !cnOverride.isOffDay {
                let name = L.t("Adjusted Workday", language: language)
                let shortName = L.t("Workday", language: language)
                appendCandidate(
                    canonicalID: "cn_adjusted_workday",
                    name: name,
                    shortName: shortName,
                    category: .adjustedWorkday,
                    region: .cn,
                    isOffDay: false
                )
            }

            var matchedCNOverride = false
            for occ in dayRaw {
                let display = displayNames(for: occ, style: nameStyle, appLanguage: language)
                if occ.category == .traditional && !includeTraditional {
                    // Still allow CN statutory override to elevate a traditional festival (e.g. Spring Festival Eve).
                    if let cnOverride, cnOverride.isOffDay {
                        matchedCNOverride = true
                        appendCandidate(
                            canonicalID: occ.canonicalID,
                            name: display.name,
                            shortName: display.shortName,
                            category: .statutory,
                            region: region,
                            isOffDay: true
                        )
                    }
                    continue
                }

                let isOff: Bool
                let finalCategory: HolidayCategory
                if region == .cn, let cnOverride {
                    if cnOverride.isOffDay {
                        matchedCNOverride = true
                        isOff = true
                        finalCategory = .statutory
                    } else {
                        isOff = false
                        finalCategory = occ.category == .statutory ? .traditional : occ.category
                    }
                } else {
                    isOff = (occ.category == .statutory)
                    finalCategory = occ.category
                }

                appendCandidate(
                    canonicalID: occ.canonicalID,
                    name: display.name,
                    shortName: display.shortName,
                    category: finalCategory,
                    region: region,
                    isOffDay: isOff
                )
            }

            // If Mainland China feed marks an extra statutory off-day (e.g. Oct 2-7 National Day span)
            // that has no offline rule on that exact date, surface the official holiday entry.
            if region == .cn, let cnOverride, cnOverride.isOffDay, !matchedCNOverride {
                let canonical = HolidayData.canonicalID(forChineseName: cnOverride.name)
                let effectiveLang =
                    (nameStyle == .native && !HolidayNativeNames.globalCanonicalIDs.contains(canonical))
                    ? "zh-Hans"
                    : language
                let name = HolidayData.localizedName(forChineseName: cnOverride.name, language: effectiveLang)
                let short = HolidayData.localizedShortName(forChineseName: cnOverride.name, language: effectiveLang)
                appendCandidate(
                    canonicalID: canonical,
                    name: name,
                    shortName: short,
                    category: .statutory,
                    region: .cn,
                    isOffDay: true
                )
            }
        }

        // 2. Evaluate user-defined recurring custom holidays.
        if !customHolidays.isEmpty {
            let lunar = ChineseCalendar.lunarDate(year: year, month: month, day: day)
            for custom in customHolidays {
                let trimmed = custom.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                let matches: Bool
                switch custom.calendarKind {
                case .solar:
                    matches = (custom.month == month && custom.day == day)
                case .lunar:
                    matches = lunar.map { !$0.isLeapMonth && $0.month == custom.month && $0.day == custom.day } ?? false
                }
                if matches {
                    appendCandidate(
                        canonicalID: "custom_\(custom.id.uuidString)",
                        name: trimmed,
                        shortName: custom.shortName,
                        category: .custom,
                        region: nil,
                        isOffDay: custom.isOffDay
                    )
                }
            }
        }

        let resolved = mergedOrder.compactMap { cid -> ResolvedDayHoliday? in
            guard let b = mergedMap[cid] else { return nil }
            return ResolvedDayHoliday(
                id: cid,
                canonicalID: b.canonicalID,
                name: b.name,
                shortName: b.shortName,
                category: b.category,
                regions: b.regions,
                isPrimaryRegion: b.isPrimaryRegion,
                isOffDayInPrimary: b.isOffDayInPrimary,
                isOffDay: b.isOffDay
            )
        }

        // Priority sort:
        // 0: Primary region statutory off-day
        // 1: Primary region traditional festival
        // 2: Secondary region statutory off-day
        // 3: Secondary region traditional festival
        // 4: Custom recurring holiday
        // 5: Adjusted workday (badge carries the work indicator; festivals stay ahead)
        return resolved.sorted { a, b in
            let pa = priorityRank(a)
            let pb = priorityRank(b)
            if pa != pb { return pa < pb }
            return false
        }
    }

    /// Returns today's statutory holiday for a specific World Clock time zone, if any.
    static func worldClockHoliday(
        for timeZone: TimeZone,
        now: Date = Date(),
        chinaStatutoryByDate: [String: HolidayDay],
        language: String,
        nameStyle: HolidayNameStyle = .native
    ) -> ResolvedDayHoliday? {
        guard let region = HolidayRegion.fromTimeZoneIdentifier(timeZone.identifier) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.year, .month, .day], from: now)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }
        let items = resolvedHolidays(
            year: y,
            month: m,
            day: d,
            regions: [region],
            includeTraditional: false,
            chinaStatutoryByDate: chinaStatutoryByDate,
            customHolidays: [],
            language: language,
            nameStyle: nameStyle
        )
        return items.first { $0.category == .statutory && $0.isOffDay }
    }

    private static func displayNames(
        for occ: RawHolidayOccurrence,
        style: HolidayNameStyle,
        appLanguage: String
    ) -> (name: String, shortName: String) {
        if style == .appLanguage || HolidayNativeNames.globalCanonicalIDs.contains(occ.canonicalID) {
            return (
                L.t(occ.nameKey, language: appLanguage),
                L.t(occ.shortKey, language: appLanguage)
            )
        }
        if let native = HolidayNativeNames.nativePair(region: occ.region, canonicalID: occ.canonicalID) {
            return native
        }
        // English-speaking / English-official regions (US, GB, CA, AU, SG, IN, AE) use their native English keys.
        return (occ.nameKey, occ.shortKey)
    }

    private static func priorityRank(_ item: ResolvedDayHoliday) -> Int {
        switch item.category {
        case .statutory:
            return item.isPrimaryRegion ? 0 : 2
        case .traditional:
            return item.isPrimaryRegion ? 1 : 3
        case .custom:
            return 4
        case .adjustedWorkday:
            return 5
        }
    }

    private struct MergedBucket {
        let canonicalID: String
        var name: String
        var shortName: String
        var category: HolidayCategory
        var regions: [HolidayRegion]
        var isPrimaryRegion: Bool
        var isOffDayInPrimary: Bool
        var isOffDay: Bool
        var namedFromPrimary: Bool
    }

    // MARK: - Rule Evaluation

    private static func computeOccurrences(year: Int, region: HolidayRegion)
        -> [String: [RawHolidayOccurrence]]
    {
        var map: [String: [RawHolidayOccurrence]] = [:]
        let defs = definitions(for: region)

        for def in defs {
            let dates = resolveDates(for: def.rule, year: year)
            for (dateKey, isObserved) in dates {
                let occ = RawHolidayOccurrence(
                    canonicalID: def.canonicalID,
                    nameKey: def.nameKey,
                    shortKey: def.shortKey,
                    category: def.category,
                    region: region,
                    isObservedSubstitute: isObserved
                )
                if !(map[dateKey]?.contains(where: { $0.canonicalID == occ.canonicalID }) ?? false) {
                    map[dateKey, default: []].append(occ)
                }
            }
        }
        return map
    }

    private static func resolveDates(for rule: HolidayRule, year: Int) -> [(String, Bool)] {
        switch rule {
        case .fixed(let month, let day, let observed):
            guard let date = makeUTCDate(year: year, month: month, day: day) else { return [] }
            let actualKey = CalendarAnnotations.dateKey(year: year, month: month, day: day)
            guard let shifted = applyObserved(date: date, rule: observed) else {
                return [(actualKey, false)]
            }
            let comps = utcGregorian.dateComponents([.year, .month, .day], from: shifted)
            guard let sy = comps.year, let sm = comps.month, let sd = comps.day else {
                return [(actualKey, false)]
            }
            let shiftedKey = CalendarAnnotations.dateKey(year: sy, month: sm, day: sd)
            if shiftedKey == actualKey { return [(actualKey, false)] }
            return [(actualKey, false), (shiftedKey, true)]

        case .nthWeekday(let month, let weekday, let nth):
            guard nth >= 1, let firstOfMonth = makeUTCDate(year: year, month: month, day: 1) else {
                return []
            }
            let firstWeekday = utcGregorian.component(.weekday, from: firstOfMonth)
            let delta = (weekday - firstWeekday + 7) % 7
            let day = 1 + delta + (nth - 1) * 7
            guard let target = makeUTCDate(year: year, month: month, day: day),
                  utcGregorian.component(.month, from: target) == month
            else { return [] }
            return [(CalendarAnnotations.dateKey(year: year, month: month, day: day), false)]

        case .lastWeekday(let month, let weekday):
            guard let first = makeUTCDate(year: year, month: month, day: 1),
                  let range = utcGregorian.range(of: .day, in: .month, for: first),
                  let lastDate = makeUTCDate(year: year, month: month, day: range.count)
            else { return [] }
            let lastWeekday = utcGregorian.component(.weekday, from: lastDate)
            let delta = (lastWeekday - weekday + 7) % 7
            let day = range.count - delta
            return [(CalendarAnnotations.dateKey(year: year, month: month, day: day), false)]

        case .weekdayBefore(let month, let day, let weekday):
            guard let anchor = makeUTCDate(year: year, month: month, day: day),
                  let prev = utcGregorian.date(byAdding: .day, value: -1, to: anchor)
            else { return [] }
            let prevWeekday = utcGregorian.component(.weekday, from: prev)
            let delta = (prevWeekday - weekday + 7) % 7
            guard let target = utcGregorian.date(byAdding: .day, value: -delta, to: prev) else {
                return []
            }
            let comps = utcGregorian.dateComponents([.year, .month, .day], from: target)
            guard let ty = comps.year, let tm = comps.month, let td = comps.day else { return [] }
            return [(CalendarAnnotations.dateKey(year: ty, month: tm, day: td), false)]

        case .easterOffset(let days):
            guard year >= 1583 else { return [] }
            let (em, ed) = EasterCalculator.easterSunday(year: year)
            guard let easter = makeUTCDate(year: year, month: em, day: ed),
                  let target = utcGregorian.date(byAdding: .day, value: days, to: easter)
            else { return [] }
            let comps = utcGregorian.dateComponents([.year, .month, .day], from: target)
            guard let ty = comps.year, let tm = comps.month, let td = comps.day else { return [] }
            return [(CalendarAnnotations.dateKey(year: ty, month: tm, day: td), false)]

        case .chineseLunar(let lunarMonth, let lunarDay, let isEve):
            guard year >= ChineseCalendar.minYear, year <= ChineseCalendar.maxYear else { return [] }
            // Check lunarYear = year - 1 and year (handles New Year's Eve / Dec festivals in Jan/Feb).
            var results: [(String, Bool)] = []
            for candidateLunarYear in [year - 1, year]
            where candidateLunarYear >= ChineseCalendar.minYear && candidateLunarYear <= ChineseCalendar.maxYear {
                let targetDay = isEve ? ChineseCalendar.monthDays(candidateLunarYear, month: 12) : lunarDay
                let targetMonth = isEve ? 12 : lunarMonth
                if let greg = ChineseCalendar.gregorianDate(
                    lunarYear: candidateLunarYear, month: targetMonth, day: targetDay
                ), greg.year == year {
                    results.append((CalendarAnnotations.dateKey(year: greg.year, month: greg.month, day: greg.day), false))
                }
            }
            return results

        case .solarTerm(let index, let observed):
            guard year >= ChineseCalendar.minYear, year <= ChineseCalendar.maxYear,
                  index >= 0, index < 24
            else { return [] }
            let base = (year - ChineseCalendar.minYear) * 24
            guard base + index < ChineseCalendarData.solarTermDays.count else { return [] }
            let month = ChineseCalendarData.solarTermMonths[index]
            let day = Int(ChineseCalendarData.solarTermDays[base + index])
            guard let date = makeUTCDate(year: year, month: month, day: day) else { return [] }
            let actualKey = CalendarAnnotations.dateKey(year: year, month: month, day: day)
            guard let shifted = applyObserved(date: date, rule: observed) else {
                return [(actualKey, false)]
            }
            let comps = utcGregorian.dateComponents([.year, .month, .day], from: shifted)
            guard let sy = comps.year, let sm = comps.month, let sd = comps.day else {
                return [(actualKey, false)]
            }
            let shiftedKey = CalendarAnnotations.dateKey(year: sy, month: sm, day: sd)
            if shiftedKey == actualKey { return [(actualKey, false)] }
            return [(actualKey, false), (shiftedKey, true)]

        case .dateTable(let table):
            guard let (month, day) = table[year] else { return [] }
            return [(CalendarAnnotations.dateKey(year: year, month: month, day: day), false)]
        }
    }

    private static func makeUTCDate(year: Int, month: Int, day: Int) -> Date? {
        utcGregorian.date(from: DateComponents(year: year, month: month, day: day))
    }

    private static func applyObserved(date: Date, rule: ObservedRule) -> Date? {
        let weekday = utcGregorian.component(.weekday, from: date)  // 1=Sun, 7=Sat
        switch rule {
        case .none:
            return nil
        case .sundayToMonday:
            return weekday == 1 ? utcGregorian.date(byAdding: .day, value: 1, to: date) : nil
        case .weekendToMonday:
            if weekday == 7 { return utcGregorian.date(byAdding: .day, value: 2, to: date) }
            if weekday == 1 { return utcGregorian.date(byAdding: .day, value: 1, to: date) }
            return nil
        }
    }

    // MARK: - Curated Popular Holidays (19 Representative Countries/Regions)

    static func definitions(for region: HolidayRegion) -> [HolidayDefinition] {
        switch region {
        case .cn: return cnHolidays
        case .hk: return hkHolidays
        case .tw: return twHolidays
        case .jp: return jpHolidays
        case .kr: return krHolidays
        case .sg: return sgHolidays
        case .th: return thHolidays
        case .vn: return vnHolidays
        case .us: return usHolidays
        case .ca: return caHolidays
        case .mx: return mxHolidays
        case .br: return brHolidays
        case .gb: return gbHolidays
        case .de: return deHolidays
        case .fr: return frHolidays
        case .it: return itHolidays
        case .au: return auHolidays
        case .in: return inHolidays
        case .ae: return aeHolidays
        }
    }

    // MARK: Shared Popular Definitions

    private static func newYear(_ observed: ObservedRule = .none) -> HolidayDefinition {
        HolidayDefinition(canonicalID: "new_year", nameKey: "New Year's Day", shortKey: "New Year", category: .statutory, rule: .fixed(month: 1, day: 1, observed: observed))
    }
    private static let valentines = HolidayDefinition(canonicalID: "valentines", nameKey: "Valentine's Day", shortKey: "Valentine", category: .traditional, rule: .fixed(month: 2, day: 14))
    private static let mothersDayMay = HolidayDefinition(canonicalID: "mothers_day", nameKey: "Mother's Day", shortKey: "Mother's", category: .traditional, rule: .nthWeekday(month: 5, weekday: 1, nth: 2))
    private static let fathersDayJun = HolidayDefinition(canonicalID: "fathers_day", nameKey: "Father's Day", shortKey: "Father's", category: .traditional, rule: .nthWeekday(month: 6, weekday: 1, nth: 3))
    private static let halloween = HolidayDefinition(canonicalID: "halloween", nameKey: "Halloween", shortKey: "Halloween", category: .traditional, rule: .fixed(month: 10, day: 31))
    private static let christmasEve = HolidayDefinition(canonicalID: "christmas_eve", nameKey: "Christmas Eve", shortKey: "Xmas Eve", category: .traditional, rule: .fixed(month: 12, day: 24))
    private static func christmas(_ observed: ObservedRule = .none, statutory: Bool = true) -> HolidayDefinition {
        HolidayDefinition(canonicalID: "christmas", nameKey: "Christmas Day", shortKey: "Christmas", category: statutory ? .statutory : .traditional, rule: .fixed(month: 12, day: 25, observed: observed))
    }
    private static func boxingDay(_ observed: ObservedRule = .none) -> HolidayDefinition {
        HolidayDefinition(canonicalID: "boxing_day", nameKey: "Boxing Day", shortKey: "Boxing", category: .statutory, rule: .fixed(month: 12, day: 26, observed: observed))
    }
    private static let newYearsEve = HolidayDefinition(canonicalID: "new_years_eve", nameKey: "New Year's Eve", shortKey: "NYE", category: .traditional, rule: .fixed(month: 12, day: 31))
    private static let goodFriday = HolidayDefinition(canonicalID: "good_friday", nameKey: "Good Friday", shortKey: "Good Fri", category: .statutory, rule: .easterOffset(days: -2))
    private static let easterSunday = HolidayDefinition(canonicalID: "easter", nameKey: "Easter Sunday", shortKey: "Easter", category: .traditional, rule: .easterOffset(days: 0))
    private static let easterMonday = HolidayDefinition(canonicalID: "easter_monday", nameKey: "Easter Monday", shortKey: "Easter M", category: .statutory, rule: .easterOffset(days: 1))
    private static let labourDayMay1 = HolidayDefinition(canonicalID: "labour_day", nameKey: "Labor Day", shortKey: "Labor Day", category: .statutory, rule: .fixed(month: 5, day: 1))

    // MARK: Precomputed Lunar/Religious Festival Tables (2020...2040)

    private static let diwaliTable: [Int: (Int, Int)] = [
        2020: (11, 14), 2021: (11, 4), 2022: (10, 24), 2023: (11, 12), 2024: (11, 1),
        2025: (10, 20), 2026: (11, 8), 2027: (10, 29), 2028: (10, 17), 2029: (11, 5),
        2030: (10, 26), 2031: (11, 14), 2032: (11, 2), 2033: (10, 22), 2034: (11, 10),
        2035: (10, 30), 2036: (10, 19), 2037: (11, 7), 2038: (10, 27), 2039: (10, 17),
        2040: (11, 4),
    ]

    private static let holiTable: [Int: (Int, Int)] = [
        2020: (3, 10), 2021: (3, 29), 2022: (3, 18), 2023: (3, 8), 2024: (3, 25),
        2025: (3, 14), 2026: (3, 4), 2027: (3, 22), 2028: (3, 11), 2029: (3, 1),
        2030: (3, 20), 2031: (3, 9), 2032: (3, 27), 2033: (3, 16), 2034: (3, 5),
        2035: (3, 24), 2036: (3, 12), 2037: (3, 2), 2038: (3, 21), 2039: (3, 10),
        2040: (3, 28),
    ]

    private static let eidAlFitrTable: [Int: (Int, Int)] = [
        2020: (5, 24), 2021: (5, 13), 2022: (5, 2), 2023: (4, 21), 2024: (4, 10),
        2025: (3, 30), 2026: (3, 20), 2027: (3, 9), 2028: (2, 26), 2029: (2, 14),
        2030: (2, 4), 2031: (1, 24), 2032: (1, 14), 2033: (1, 2), 2034: (12, 12),
        2035: (12, 1), 2036: (11, 19), 2037: (11, 9), 2038: (10, 29), 2039: (10, 19),
        2040: (10, 7),
    ]

    private static let eidAlAdhaTable: [Int: (Int, Int)] = [
        2020: (7, 31), 2021: (7, 20), 2022: (7, 9), 2023: (6, 28), 2024: (6, 16),
        2025: (6, 6), 2026: (5, 27), 2027: (5, 16), 2028: (5, 5), 2029: (4, 24),
        2030: (4, 13), 2031: (4, 2), 2032: (3, 22), 2033: (3, 11), 2034: (3, 1),
        2035: (2, 18), 2036: (2, 7), 2037: (1, 27), 2038: (1, 16), 2039: (1, 6),
        2040: (12, 15),
    ]

    private static let vesakTable: [Int: (Int, Int)] = [
        2020: (5, 7), 2021: (5, 26), 2022: (5, 15), 2023: (6, 2), 2024: (5, 22),
        2025: (5, 12), 2026: (5, 31), 2027: (5, 20), 2028: (5, 9), 2029: (5, 27),
        2030: (5, 17), 2031: (5, 6), 2032: (5, 24), 2033: (5, 13), 2034: (6, 1),
        2035: (5, 22), 2036: (5, 10), 2037: (5, 29), 2038: (5, 18), 2039: (5, 7),
        2040: (5, 26),
    ]

    private static let loyKrathongTable: [Int: (Int, Int)] = [
        2020: (10, 31), 2021: (11, 19), 2022: (11, 8), 2023: (11, 27), 2024: (11, 15),
        2025: (11, 5), 2026: (11, 24), 2027: (11, 13), 2028: (11, 1), 2029: (11, 20),
        2030: (11, 9), 2031: (11, 28), 2032: (11, 17), 2033: (11, 6), 2034: (11, 25),
        2035: (11, 14), 2036: (11, 2), 2037: (11, 21), 2038: (11, 11), 2039: (10, 31),
        2040: (11, 18),
    ]

    // MARK: 1. China (Mainland)
    private static let cnHolidays: [HolidayDefinition] = [
        newYear(),
        HolidayDefinition(canonicalID: "lunar_new_year_eve", nameKey: "Chinese New Year's Eve", shortKey: "CNY Eve", category: .statutory, rule: .chineseLunar(month: 12, day: 30, isEve: true)),
        HolidayDefinition(canonicalID: "lunar_new_year", nameKey: "Spring Festival", shortKey: "Lunar NY", category: .statutory, rule: .chineseLunar(month: 1, day: 1)),
        HolidayDefinition(canonicalID: "lantern_festival", nameKey: "Lantern Festival", shortKey: "Lantern", category: .traditional, rule: .chineseLunar(month: 1, day: 15)),
        HolidayDefinition(canonicalID: "qingming", nameKey: "Qingming Festival", shortKey: "Qingming", category: .statutory, rule: .solarTerm(index: 6)),
        labourDayMay1,
        HolidayDefinition(canonicalID: "dragon_boat", nameKey: "Dragon Boat Festival", shortKey: "Dragon B", category: .statutory, rule: .chineseLunar(month: 5, day: 5)),
        HolidayDefinition(canonicalID: "qixi", nameKey: "Qixi Festival", shortKey: "Qixi", category: .traditional, rule: .chineseLunar(month: 7, day: 7)),
        HolidayDefinition(canonicalID: "mid_autumn", nameKey: "Mid-Autumn Festival", shortKey: "Mid-Aut", category: .statutory, rule: .chineseLunar(month: 8, day: 15)),
        HolidayDefinition(canonicalID: "cn_national_day", nameKey: "National Day", shortKey: "National", category: .statutory, rule: .fixed(month: 10, day: 1)),
        HolidayDefinition(canonicalID: "double_ninth", nameKey: "Double Ninth Festival", shortKey: "Chongyang", category: .traditional, rule: .chineseLunar(month: 9, day: 9)),
        HolidayDefinition(canonicalID: "laba", nameKey: "Laba Festival", shortKey: "Laba", category: .traditional, rule: .chineseLunar(month: 12, day: 8)),
        HolidayDefinition(canonicalID: "little_new_year", nameKey: "Little New Year", shortKey: "Xiaonian", category: .traditional, rule: .chineseLunar(month: 12, day: 23)),
    ]

    // MARK: 2. Hong Kong
    private static let hkHolidays: [HolidayDefinition] = [
        newYear(.sundayToMonday),
        HolidayDefinition(canonicalID: "lunar_new_year", nameKey: "Lunar New Year", shortKey: "Lunar NY", category: .statutory, rule: .chineseLunar(month: 1, day: 1)),
        HolidayDefinition(canonicalID: "qingming", nameKey: "Ching Ming Festival", shortKey: "Qingming", category: .statutory, rule: .solarTerm(index: 6, observed: .sundayToMonday)),
        goodFriday,
        easterMonday,
        labourDayMay1,
        HolidayDefinition(canonicalID: "buddha_birthday", nameKey: "Buddha's Birthday", shortKey: "Buddha", category: .statutory, rule: .chineseLunar(month: 4, day: 8)),
        HolidayDefinition(canonicalID: "dragon_boat", nameKey: "Tuen Ng Festival", shortKey: "Dragon B", category: .statutory, rule: .chineseLunar(month: 5, day: 5)),
        HolidayDefinition(canonicalID: "hksar_day", nameKey: "HKSAR Establishment Day", shortKey: "HKSAR", category: .statutory, rule: .fixed(month: 7, day: 1, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "mid_autumn", nameKey: "Mid-Autumn Festival", shortKey: "Mid-Aut", category: .statutory, rule: .chineseLunar(month: 8, day: 15)),
        HolidayDefinition(canonicalID: "cn_national_day", nameKey: "National Day", shortKey: "National", category: .statutory, rule: .fixed(month: 10, day: 1, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "double_ninth", nameKey: "Chung Yeung Festival", shortKey: "Chongyang", category: .statutory, rule: .chineseLunar(month: 9, day: 9)),
        christmas(.sundayToMonday),
        boxingDay(.sundayToMonday),
    ]

    // MARK: 3. Taiwan
    private static let twHolidays: [HolidayDefinition] = [
        newYear(),
        HolidayDefinition(canonicalID: "lunar_new_year_eve", nameKey: "Lunar New Year's Eve", shortKey: "CNY Eve", category: .statutory, rule: .chineseLunar(month: 12, day: 30, isEve: true)),
        HolidayDefinition(canonicalID: "lunar_new_year", nameKey: "Lunar New Year", shortKey: "Lunar NY", category: .statutory, rule: .chineseLunar(month: 1, day: 1)),
        HolidayDefinition(canonicalID: "lantern_festival", nameKey: "Lantern Festival", shortKey: "Lantern", category: .traditional, rule: .chineseLunar(month: 1, day: 15)),
        HolidayDefinition(canonicalID: "tw_peace_day", nameKey: "Peace Memorial Day", shortKey: "228 Day", category: .statutory, rule: .fixed(month: 2, day: 28)),
        HolidayDefinition(canonicalID: "tw_childrens_day", nameKey: "Children's Day", shortKey: "Children", category: .statutory, rule: .fixed(month: 4, day: 4)),
        HolidayDefinition(canonicalID: "qingming", nameKey: "Tomb Sweeping Day", shortKey: "Qingming", category: .statutory, rule: .solarTerm(index: 6)),
        labourDayMay1,
        HolidayDefinition(canonicalID: "dragon_boat", nameKey: "Dragon Boat Festival", shortKey: "Dragon B", category: .statutory, rule: .chineseLunar(month: 5, day: 5)),
        HolidayDefinition(canonicalID: "mid_autumn", nameKey: "Mid-Autumn Festival", shortKey: "Mid-Aut", category: .statutory, rule: .chineseLunar(month: 8, day: 15)),
        HolidayDefinition(canonicalID: "tw_double_tenth", nameKey: "Double Tenth Day", shortKey: "10/10 Day", category: .statutory, rule: .fixed(month: 10, day: 10)),
    ]

    // MARK: 4. Japan
    private static let jpHolidays: [HolidayDefinition] = [
        newYear(.sundayToMonday),
        HolidayDefinition(canonicalID: "jp_coming_of_age", nameKey: "Coming of Age Day", shortKey: "Adult Day", category: .statutory, rule: .nthWeekday(month: 1, weekday: 2, nth: 2)),
        HolidayDefinition(canonicalID: "jp_foundation", nameKey: "National Foundation Day", shortKey: "Found. D", category: .statutory, rule: .fixed(month: 2, day: 11, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "jp_emperors_birthday", nameKey: "Emperor's Birthday", shortKey: "Emperor", category: .statutory, rule: .fixed(month: 2, day: 23, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "jp_hinamatsuri", nameKey: "Hinamatsuri", shortKey: "Hina", category: .traditional, rule: .fixed(month: 3, day: 3)),
        HolidayDefinition(canonicalID: "jp_vernal_equinox", nameKey: "Vernal Equinox Day", shortKey: "Vernal Eq", category: .statutory, rule: .solarTerm(index: 5, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "jp_showa", nameKey: "Showa Day", shortKey: "Showa", category: .statutory, rule: .fixed(month: 4, day: 29, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "jp_constitution", nameKey: "Constitution Memorial Day", shortKey: "Const.", category: .statutory, rule: .fixed(month: 5, day: 3)),
        HolidayDefinition(canonicalID: "jp_childrens_day", nameKey: "Children's Day", shortKey: "Children", category: .statutory, rule: .fixed(month: 5, day: 5, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "jp_tanabata", nameKey: "Tanabata", shortKey: "Tanabata", category: .traditional, rule: .fixed(month: 7, day: 7)),
        HolidayDefinition(canonicalID: "jp_marine_day", nameKey: "Marine Day", shortKey: "Marine", category: .statutory, rule: .nthWeekday(month: 7, weekday: 2, nth: 3)),
        HolidayDefinition(canonicalID: "jp_mountain_day", nameKey: "Mountain Day", shortKey: "Mountain", category: .statutory, rule: .fixed(month: 8, day: 11, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "jp_obon", nameKey: "Obon Festival", shortKey: "Obon", category: .traditional, rule: .fixed(month: 8, day: 15)),
        HolidayDefinition(canonicalID: "jp_respect_aged", nameKey: "Respect for the Aged Day", shortKey: "Aged Day", category: .statutory, rule: .nthWeekday(month: 9, weekday: 2, nth: 3)),
        HolidayDefinition(canonicalID: "jp_autumnal_equinox", nameKey: "Autumnal Equinox Day", shortKey: "Autumn Eq", category: .statutory, rule: .solarTerm(index: 17, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "jp_culture_day", nameKey: "Culture Day", shortKey: "Culture", category: .statutory, rule: .fixed(month: 11, day: 3, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "jp_labor_thanksgiving", nameKey: "Labor Thanksgiving Day", shortKey: "Labor Thx", category: .statutory, rule: .fixed(month: 11, day: 23, observed: .sundayToMonday)),
        christmas(statutory: false),
        newYearsEve,
    ]

    // MARK: 5. South Korea
    private static let krHolidays: [HolidayDefinition] = [
        newYear(),
        HolidayDefinition(canonicalID: "lunar_new_year", nameKey: "Seollal", shortKey: "Seollal", category: .statutory, rule: .chineseLunar(month: 1, day: 1)),
        HolidayDefinition(canonicalID: "kr_march_1", nameKey: "Independence Movement Day", shortKey: "Mar 1", category: .statutory, rule: .fixed(month: 3, day: 1, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "kr_childrens_day", nameKey: "Children's Day", shortKey: "Children", category: .statutory, rule: .fixed(month: 5, day: 5, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "buddha_birthday", nameKey: "Buddha's Birthday", shortKey: "Buddha", category: .statutory, rule: .chineseLunar(month: 4, day: 8)),
        HolidayDefinition(canonicalID: "kr_memorial", nameKey: "Memorial Day", shortKey: "Memorial", category: .statutory, rule: .fixed(month: 6, day: 6)),
        HolidayDefinition(canonicalID: "kr_liberation", nameKey: "Liberation Day", shortKey: "Liberat.", category: .statutory, rule: .fixed(month: 8, day: 15, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "mid_autumn", nameKey: "Chuseok", shortKey: "Chuseok", category: .statutory, rule: .chineseLunar(month: 8, day: 15)),
        HolidayDefinition(canonicalID: "kr_foundation", nameKey: "National Foundation Day", shortKey: "Found. D", category: .statutory, rule: .fixed(month: 10, day: 3, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "kr_hangul", nameKey: "Hangul Day", shortKey: "Hangul", category: .statutory, rule: .fixed(month: 10, day: 9, observed: .sundayToMonday)),
        christmas(),
    ]

    // MARK: 6. Singapore
    private static let sgHolidays: [HolidayDefinition] = [
        newYear(.sundayToMonday),
        HolidayDefinition(canonicalID: "lunar_new_year", nameKey: "Chinese New Year", shortKey: "Lunar NY", category: .statutory, rule: .chineseLunar(month: 1, day: 1)),
        HolidayDefinition(canonicalID: "eid_al_fitr", nameKey: "Hari Raya Puasa", shortKey: "Raya P.", category: .statutory, rule: .dateTable(eidAlFitrTable)),
        goodFriday,
        labourDayMay1,
        HolidayDefinition(canonicalID: "vesak", nameKey: "Vesak Day", shortKey: "Vesak", category: .statutory, rule: .dateTable(vesakTable)),
        HolidayDefinition(canonicalID: "eid_al_adha", nameKey: "Hari Raya Haji", shortKey: "Raya H.", category: .statutory, rule: .dateTable(eidAlAdhaTable)),
        HolidayDefinition(canonicalID: "sg_national_day", nameKey: "National Day", shortKey: "SG Nat.", category: .statutory, rule: .fixed(month: 8, day: 9, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "mid_autumn", nameKey: "Mid-Autumn Festival", shortKey: "Mid-Aut", category: .traditional, rule: .chineseLunar(month: 8, day: 15)),
        HolidayDefinition(canonicalID: "diwali", nameKey: "Deepavali", shortKey: "Diwali", category: .statutory, rule: .dateTable(diwaliTable)),
        christmas(.sundayToMonday),
    ]

    // MARK: 7. Thailand
    private static let thHolidays: [HolidayDefinition] = [
        newYear(.sundayToMonday),
        HolidayDefinition(canonicalID: "th_chakri", nameKey: "Chakri Memorial Day", shortKey: "Chakri", category: .statutory, rule: .fixed(month: 4, day: 6)),
        HolidayDefinition(canonicalID: "th_songkran", nameKey: "Songkran Festival", shortKey: "Songkran", category: .statutory, rule: .fixed(month: 4, day: 13)),
        labourDayMay1,
        HolidayDefinition(canonicalID: "vesak", nameKey: "Visakha Bucha Day", shortKey: "Vesak", category: .statutory, rule: .dateTable(vesakTable)),
        HolidayDefinition(canonicalID: "th_kings_birthday", nameKey: "King's Birthday", shortKey: "King BD", category: .statutory, rule: .fixed(month: 7, day: 28)),
        HolidayDefinition(canonicalID: "th_mothers_day", nameKey: "Mother's Day", shortKey: "Mother's", category: .statutory, rule: .fixed(month: 8, day: 12)),
        HolidayDefinition(canonicalID: "th_loy_krathong", nameKey: "Loy Krathong", shortKey: "Krathong", category: .traditional, rule: .dateTable(loyKrathongTable)),
        HolidayDefinition(canonicalID: "th_national_day", nameKey: "National Day", shortKey: "TH Nat.", category: .statutory, rule: .fixed(month: 12, day: 5)),
        newYearsEve,
    ]

    // MARK: 8. Vietnam
    private static let vnHolidays: [HolidayDefinition] = [
        newYear(),
        HolidayDefinition(canonicalID: "lunar_new_year_eve", nameKey: "Tet Eve", shortKey: "Tet Eve", category: .statutory, rule: .chineseLunar(month: 12, day: 30, isEve: true)),
        HolidayDefinition(canonicalID: "lunar_new_year", nameKey: "Tet Holiday", shortKey: "Tet", category: .statutory, rule: .chineseLunar(month: 1, day: 1)),
        HolidayDefinition(canonicalID: "vn_hung_kings", nameKey: "Hung Kings' Festival", shortKey: "Hung K.", category: .statutory, rule: .chineseLunar(month: 3, day: 10)),
        HolidayDefinition(canonicalID: "vn_reunification", nameKey: "Reunification Day", shortKey: "Reunif.", category: .statutory, rule: .fixed(month: 4, day: 30)),
        labourDayMay1,
        HolidayDefinition(canonicalID: "vn_national_day", nameKey: "National Day", shortKey: "VN Nat.", category: .statutory, rule: .fixed(month: 9, day: 2)),
        HolidayDefinition(canonicalID: "mid_autumn", nameKey: "Mid-Autumn Festival", shortKey: "Mid-Aut", category: .traditional, rule: .chineseLunar(month: 8, day: 15)),
    ]

    // MARK: 9. United States
    private static let usHolidays: [HolidayDefinition] = [
        newYear(),
        HolidayDefinition(canonicalID: "us_mlk", nameKey: "Martin Luther King Jr. Day", shortKey: "MLK Day", category: .statutory, rule: .nthWeekday(month: 1, weekday: 2, nth: 3)),
        valentines,
        HolidayDefinition(canonicalID: "us_presidents", nameKey: "Presidents' Day", shortKey: "Presid.", category: .statutory, rule: .nthWeekday(month: 2, weekday: 2, nth: 3)),
        easterSunday,
        mothersDayMay,
        HolidayDefinition(canonicalID: "us_memorial", nameKey: "Memorial Day", shortKey: "Memorial", category: .statutory, rule: .lastWeekday(month: 5, weekday: 2)),
        fathersDayJun,
        HolidayDefinition(canonicalID: "us_juneteenth", nameKey: "Juneteenth", shortKey: "Junete.", category: .statutory, rule: .fixed(month: 6, day: 19)),
        HolidayDefinition(canonicalID: "us_independence", nameKey: "Independence Day", shortKey: "July 4th", category: .statutory, rule: .fixed(month: 7, day: 4)),
        HolidayDefinition(canonicalID: "us_labor", nameKey: "Labor Day", shortKey: "Labor Day", category: .statutory, rule: .nthWeekday(month: 9, weekday: 2, nth: 1)),
        halloween,
        HolidayDefinition(canonicalID: "us_veterans", nameKey: "Veterans Day", shortKey: "Veterans", category: .statutory, rule: .fixed(month: 11, day: 11)),
        HolidayDefinition(canonicalID: "us_thanksgiving", nameKey: "Thanksgiving Day", shortKey: "Thanksg.", category: .statutory, rule: .nthWeekday(month: 11, weekday: 5, nth: 4)),
        christmasEve,
        christmas(),
        newYearsEve,
    ]

    // MARK: 10. Canada
    private static let caHolidays: [HolidayDefinition] = [
        newYear(),
        valentines,
        goodFriday,
        easterSunday,
        mothersDayMay,
        HolidayDefinition(canonicalID: "ca_victoria", nameKey: "Victoria Day", shortKey: "Victoria", category: .statutory, rule: .weekdayBefore(month: 5, day: 25, weekday: 2)),
        fathersDayJun,
        HolidayDefinition(canonicalID: "ca_canada_day", nameKey: "Canada Day", shortKey: "Canada D", category: .statutory, rule: .fixed(month: 7, day: 1, observed: .sundayToMonday)),
        HolidayDefinition(canonicalID: "us_labor", nameKey: "Labour Day", shortKey: "Labour", category: .statutory, rule: .nthWeekday(month: 9, weekday: 2, nth: 1)),
        HolidayDefinition(canonicalID: "ca_thanksgiving", nameKey: "Thanksgiving", shortKey: "Thanksg.", category: .statutory, rule: .nthWeekday(month: 10, weekday: 2, nth: 2)),
        halloween,
        HolidayDefinition(canonicalID: "ca_remembrance", nameKey: "Remembrance Day", shortKey: "Rememb.", category: .statutory, rule: .fixed(month: 11, day: 11)),
        christmas(),
        boxingDay(),
    ]

    // MARK: 11. Mexico
    private static let mxHolidays: [HolidayDefinition] = [
        newYear(),
        HolidayDefinition(canonicalID: "mx_constitution", nameKey: "Constitution Day", shortKey: "Const.", category: .statutory, rule: .nthWeekday(month: 2, weekday: 2, nth: 1)),
        valentines,
        HolidayDefinition(canonicalID: "mx_benito_juarez", nameKey: "Benito Juarez's Birthday", shortKey: "Juarez", category: .statutory, rule: .nthWeekday(month: 3, weekday: 2, nth: 3)),
        easterSunday,
        labourDayMay1,
        HolidayDefinition(canonicalID: "mx_cinco_de_mayo", nameKey: "Cinco de Mayo", shortKey: "5 de Mayo", category: .traditional, rule: .fixed(month: 5, day: 5)),
        HolidayDefinition(canonicalID: "mx_independence", nameKey: "Independence Day", shortKey: "MX Indep", category: .statutory, rule: .fixed(month: 9, day: 16)),
        HolidayDefinition(canonicalID: "mx_day_of_dead", nameKey: "Day of the Dead", shortKey: "Dia Muer", category: .traditional, rule: .fixed(month: 11, day: 2)),
        HolidayDefinition(canonicalID: "mx_revolution", nameKey: "Revolution Day", shortKey: "Revol.", category: .statutory, rule: .nthWeekday(month: 11, weekday: 2, nth: 3)),
        christmas(),
    ]

    // MARK: 12. Brazil
    private static let brHolidays: [HolidayDefinition] = [
        newYear(),
        HolidayDefinition(canonicalID: "br_carnival", nameKey: "Carnival", shortKey: "Carnival", category: .traditional, rule: .easterOffset(days: -47)),
        goodFriday,
        easterSunday,
        HolidayDefinition(canonicalID: "br_tiradentes", nameKey: "Tiradentes Day", shortKey: "Tiraden.", category: .statutory, rule: .fixed(month: 4, day: 21)),
        labourDayMay1,
        HolidayDefinition(canonicalID: "br_independence", nameKey: "Independence Day", shortKey: "BR Indep", category: .statutory, rule: .fixed(month: 9, day: 7)),
        HolidayDefinition(canonicalID: "br_aparecida", nameKey: "Our Lady of Aparecida", shortKey: "Aparec.", category: .statutory, rule: .fixed(month: 10, day: 12)),
        HolidayDefinition(canonicalID: "br_republic", nameKey: "Republic Day", shortKey: "Republic", category: .statutory, rule: .fixed(month: 11, day: 15)),
        christmas(),
    ]

    // MARK: 13. United Kingdom
    private static let gbHolidays: [HolidayDefinition] = [
        newYear(.weekendToMonday),
        valentines,
        goodFriday,
        easterSunday,
        easterMonday,
        HolidayDefinition(canonicalID: "gb_early_may", nameKey: "Early May Bank Holiday", shortKey: "May Bank", category: .statutory, rule: .nthWeekday(month: 5, weekday: 2, nth: 1)),
        HolidayDefinition(canonicalID: "gb_spring_bank", nameKey: "Spring Bank Holiday", shortKey: "Spring B", category: .statutory, rule: .lastWeekday(month: 5, weekday: 2)),
        fathersDayJun,
        HolidayDefinition(canonicalID: "gb_summer_bank", nameKey: "Summer Bank Holiday", shortKey: "Summer B", category: .statutory, rule: .lastWeekday(month: 8, weekday: 2)),
        halloween,
        HolidayDefinition(canonicalID: "gb_guy_fawkes", nameKey: "Guy Fawkes Night", shortKey: "Bonfire", category: .traditional, rule: .fixed(month: 11, day: 5)),
        christmasEve,
        christmas(.weekendToMonday),
        boxingDay(.weekendToMonday),
        newYearsEve,
    ]

    // MARK: 14. Germany
    private static let deHolidays: [HolidayDefinition] = [
        newYear(),
        valentines,
        goodFriday,
        easterSunday,
        easterMonday,
        labourDayMay1,
        mothersDayMay,
        HolidayDefinition(canonicalID: "ascension_day", nameKey: "Ascension Day", shortKey: "Ascens.", category: .statutory, rule: .easterOffset(days: 39)),
        HolidayDefinition(canonicalID: "whit_monday", nameKey: "Whit Monday", shortKey: "Whit Mon", category: .statutory, rule: .easterOffset(days: 50)),
        HolidayDefinition(canonicalID: "de_unity", nameKey: "German Unity Day", shortKey: "Unity D", category: .statutory, rule: .fixed(month: 10, day: 3)),
        christmasEve,
        christmas(),
        HolidayDefinition(canonicalID: "boxing_day", nameKey: "Second Christmas Day", shortKey: "Xmas 2", category: .statutory, rule: .fixed(month: 12, day: 26)),
        newYearsEve,
    ]

    // MARK: 15. France
    private static let frHolidays: [HolidayDefinition] = [
        newYear(),
        valentines,
        easterSunday,
        easterMonday,
        labourDayMay1,
        HolidayDefinition(canonicalID: "fr_victory", nameKey: "Victory in Europe Day", shortKey: "VE Day", category: .statutory, rule: .fixed(month: 5, day: 8)),
        HolidayDefinition(canonicalID: "ascension_day", nameKey: "Ascension Day", shortKey: "Ascens.", category: .statutory, rule: .easterOffset(days: 39)),
        HolidayDefinition(canonicalID: "whit_monday", nameKey: "Whit Monday", shortKey: "Whit Mon", category: .statutory, rule: .easterOffset(days: 50)),
        HolidayDefinition(canonicalID: "fr_bastille", nameKey: "Bastille Day", shortKey: "Bastille", category: .statutory, rule: .fixed(month: 7, day: 14)),
        HolidayDefinition(canonicalID: "assumption_day", nameKey: "Assumption Day", shortKey: "Assump.", category: .statutory, rule: .fixed(month: 8, day: 15)),
        HolidayDefinition(canonicalID: "all_saints", nameKey: "All Saints' Day", shortKey: "All Saint", category: .statutory, rule: .fixed(month: 11, day: 1)),
        HolidayDefinition(canonicalID: "fr_armistice", nameKey: "Armistice Day", shortKey: "Armist.", category: .statutory, rule: .fixed(month: 11, day: 11)),
        christmasEve,
        christmas(),
        newYearsEve,
    ]

    // MARK: 16. Italy
    private static let itHolidays: [HolidayDefinition] = [
        newYear(),
        HolidayDefinition(canonicalID: "epiphany", nameKey: "Epiphany", shortKey: "Epiphany", category: .statutory, rule: .fixed(month: 1, day: 6)),
        valentines,
        easterSunday,
        easterMonday,
        HolidayDefinition(canonicalID: "it_liberation", nameKey: "Liberation Day", shortKey: "Liberat.", category: .statutory, rule: .fixed(month: 4, day: 25)),
        labourDayMay1,
        HolidayDefinition(canonicalID: "it_republic", nameKey: "Republic Day", shortKey: "Republic", category: .statutory, rule: .fixed(month: 6, day: 2)),
        HolidayDefinition(canonicalID: "assumption_day", nameKey: "Ferragosto", shortKey: "Ferrag.", category: .statutory, rule: .fixed(month: 8, day: 15)),
        HolidayDefinition(canonicalID: "all_saints", nameKey: "All Saints' Day", shortKey: "All Saint", category: .statutory, rule: .fixed(month: 11, day: 1)),
        christmas(),
        HolidayDefinition(canonicalID: "boxing_day", nameKey: "St. Stephen's Day", shortKey: "Stephen", category: .statutory, rule: .fixed(month: 12, day: 26)),
    ]

    // MARK: 17. Australia
    private static let auHolidays: [HolidayDefinition] = [
        newYear(.weekendToMonday),
        HolidayDefinition(canonicalID: "au_australia_day", nameKey: "Australia Day", shortKey: "Aus Day", category: .statutory, rule: .fixed(month: 1, day: 26, observed: .weekendToMonday)),
        valentines,
        goodFriday,
        easterSunday,
        easterMonday,
        HolidayDefinition(canonicalID: "au_anzac", nameKey: "ANZAC Day", shortKey: "ANZAC", category: .statutory, rule: .fixed(month: 4, day: 25)),
        mothersDayMay,
        HolidayDefinition(canonicalID: "au_kings_birthday", nameKey: "King's Birthday", shortKey: "King BD", category: .statutory, rule: .nthWeekday(month: 6, weekday: 2, nth: 2)),
        christmas(.weekendToMonday),
        boxingDay(.weekendToMonday),
        newYearsEve,
    ]

    // MARK: 18. India
    private static let inHolidays: [HolidayDefinition] = [
        newYear(),
        HolidayDefinition(canonicalID: "in_republic", nameKey: "Republic Day", shortKey: "Republic", category: .statutory, rule: .fixed(month: 1, day: 26)),
        HolidayDefinition(canonicalID: "in_holi", nameKey: "Holi", shortKey: "Holi", category: .traditional, rule: .dateTable(holiTable)),
        HolidayDefinition(canonicalID: "eid_al_fitr", nameKey: "Eid al-Fitr", shortKey: "Eid Fitr", category: .statutory, rule: .dateTable(eidAlFitrTable)),
        goodFriday,
        HolidayDefinition(canonicalID: "eid_al_adha", nameKey: "Eid al-Adha", shortKey: "Eid Adha", category: .statutory, rule: .dateTable(eidAlAdhaTable)),
        HolidayDefinition(canonicalID: "in_independence", nameKey: "Independence Day", shortKey: "IN Indep", category: .statutory, rule: .fixed(month: 8, day: 15)),
        HolidayDefinition(canonicalID: "in_gandhi", nameKey: "Gandhi Jayanti", shortKey: "Gandhi", category: .statutory, rule: .fixed(month: 10, day: 2)),
        HolidayDefinition(canonicalID: "diwali", nameKey: "Diwali", shortKey: "Diwali", category: .statutory, rule: .dateTable(diwaliTable)),
        christmas(),
    ]

    // MARK: 19. United Arab Emirates
    private static let aeHolidays: [HolidayDefinition] = [
        newYear(),
        HolidayDefinition(canonicalID: "eid_al_fitr", nameKey: "Eid al-Fitr", shortKey: "Eid Fitr", category: .statutory, rule: .dateTable(eidAlFitrTable)),
        HolidayDefinition(canonicalID: "eid_al_adha", nameKey: "Eid al-Adha", shortKey: "Eid Adha", category: .statutory, rule: .dateTable(eidAlAdhaTable)),
        HolidayDefinition(canonicalID: "ae_national_day", nameKey: "UAE National Day", shortKey: "UAE Nat.", category: .statutory, rule: .fixed(month: 12, day: 2)),
    ]
}
