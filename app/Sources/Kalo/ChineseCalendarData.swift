import Foundation

/// Static Chinese calendar tables covering Gregorian years 1900...2100.
///
/// Data provenance:
/// - Lunar month lengths and leap months were generated from `lunar_python` (寿星天文历)
///   and verified day-by-day against it for 1900-01-31...2100-12-31 (73,414 days, zero mismatches).
/// - Solar term dates were generated from the same source and verified for the full range.
///
/// The tables are embedded so Kalo never depends on the user's system calendar or on
/// ICU's Chinese calendar (which returns day 0 for 2057-09-28).
///
/// The Chinese month/day/festival/solar-term strings are locale-specific runtime formatting
/// strings for the Chinese calendar, not UI copy; they are intentionally kept together here.
enum ChineseCalendarData {
    static let minYear = 1900
    static let maxYear = 2100

    /// Bit-packed lunar year descriptors, indexed by `lunarYear - 1900`.
    /// - bits 0...3: leap month (0 = none, 1...12)
    /// - bit 16 (`0x10000`): leap month has 30 days
    /// - bit `0x10000 >> month`: month has 30 days (clear = 29 days)
    static let lunarInfo: [UInt32] = [
        0x04bd8, 0x04ae0, 0x0a570, 0x054d5, 0x0d260, 0x0d950, 0x16554, 0x056a0,
        0x09ad0, 0x055d2, 0x04ae0, 0x0a5b6, 0x0a4d0, 0x0d250, 0x1d255, 0x0b540,
        0x0d6a0, 0x0ada2, 0x095b0, 0x14977, 0x04970, 0x0a4b0, 0x0b4b5, 0x06a50,
        0x06d40, 0x1ab54, 0x02b60, 0x09570, 0x052f2, 0x04970, 0x06566, 0x0d4a0,
        0x0ea50, 0x16a95, 0x05ad0, 0x02b60, 0x186e3, 0x092e0, 0x1c8d7, 0x0c950,
        0x0d4a0, 0x1d8a6, 0x0b550, 0x056a0, 0x1a5b4, 0x025d0, 0x092d0, 0x0d2b2,
        0x0a950, 0x0b557, 0x06ca0, 0x0b550, 0x15355, 0x04da0, 0x0a5b0, 0x14573,
        0x052b0, 0x0a9a8, 0x0e950, 0x06aa0, 0x0aea6, 0x0ab50, 0x04b60, 0x0aae4,
        0x0a570, 0x05260, 0x0f263, 0x0d950, 0x05b57, 0x056a0, 0x096d0, 0x04dd5,
        0x04ad0, 0x0a4d0, 0x0d4d4, 0x0d250, 0x0d558, 0x0b540, 0x0b6a0, 0x195a6,
        0x095b0, 0x049b0, 0x0a974, 0x0a4b0, 0x0b27a, 0x06a50, 0x06d40, 0x0af46,
        0x0ab60, 0x09570, 0x04af5, 0x04970, 0x064b0, 0x074a3, 0x0ea50, 0x06b58,
        0x05ac0, 0x0ab60, 0x096d5, 0x092e0, 0x0c960, 0x0d954, 0x0d4a0, 0x0da50,
        0x07552, 0x056a0, 0x0abb7, 0x025d0, 0x092d0, 0x0cab5, 0x0a950, 0x0b4a0,
        0x0baa4, 0x0ad50, 0x055d9, 0x04ba0, 0x0a5b0, 0x15176, 0x052b0, 0x0a930,
        0x07954, 0x06aa0, 0x0ad50, 0x05b52, 0x04b60, 0x0a6e6, 0x0a4e0, 0x0d260,
        0x0ea65, 0x0d530, 0x05aa0, 0x076a3, 0x096d0, 0x04afb, 0x04ad0, 0x0a4d0,
        0x1d0b6, 0x0d250, 0x0d520, 0x0dd45, 0x0b5a0, 0x056d0, 0x055b2, 0x049b0,
        0x0a577, 0x0a4b0, 0x0aa50, 0x1b255, 0x06d20, 0x0ada0, 0x14b63, 0x09370,
        0x049f8, 0x04970, 0x064b0, 0x168a6, 0x0ea50, 0x06b20, 0x1a6c4, 0x0aae0,
        0x092e0, 0x0d2e3, 0x0c960, 0x0d557, 0x0d4a0, 0x0da50, 0x05d55, 0x056a0,
        0x0a6d0, 0x055d4, 0x052d0, 0x0a9b8, 0x0a950, 0x0b4a0, 0x0b6a6, 0x0ad50,
        0x055a0, 0x0aba4, 0x0a5b0, 0x052b0, 0x0b273, 0x06930, 0x07337, 0x06aa0,
        0x0ad50, 0x14b55, 0x04b60, 0x0a570, 0x054e4, 0x0d160, 0x0e968, 0x0d520,
        0x0daa0, 0x16aa6, 0x056d0, 0x04ae0, 0x0a9d4, 0x0a2d0, 0x0d150, 0x0f252,
        0x0d520,
    ]

    /// Base64-encoded solar term day-of-month table.
    /// 24 bytes per year, indexed by `(year - 1900) * 24 + termIndex`.
    /// Each term's Gregorian month is fixed by `solarTermMonths`.
    private static let solarTermDaysBase64Chunks: [String] = [
        "BhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwYVBRUGFgYWCBcIGAgYCRgIFwgWBhUFEwYVBhUGFgcWCBgIGAgYCRgIFwgXBhUF",
        "FAcWBhUHFgcWCBgJGAkYCRgIFwgXBxUFFAYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwYVBRUGFgYWCBcIGAgYCRgIFwgWBhUFEwYV",
        "BhUGFgYWCBgIGAgYCRgIFwgXBhUFFAcWBhUHFgcWCBgJGAkYCRgIFwgXBxUFFAYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwYVBRUG",
        "FgYWCBcIGAgYCRgIFwgWBhUFEwYVBhUGFgYWCBgIGAgYCRgIFwgXBhUFFAcWBhUHFgcWCBgJGAkYCRgIFwgXBxUFFAYVBRQGFQYW",
        "BxcIFwgXCRgIFgcWBhQEEwYVBRUGFgYWCBcIGAgXCRgIFwgWBhUEEwYVBRUGFgYWCBgIGAgYCRgIFwgXBhUFFAYWBhUGFgcWCBgI",
        "GAkYCRgIFwgXBhUFFAYVBRQGFQYWBxcIFwgXCBgIFgcWBhQEEwYVBRUGFQYWCBcIGAgXCRgIFwgWBhUEEwYVBRUGFgYWCBgIGAgY",
        "CRgIFwgWBhUFFAYWBhUGFgcWCBgIGAkYCRgIFwgXBhUFFAYVBRQGFQYWBxcIFwgXCBgIFgcWBhQEEwYVBRQGFQYWCBcIGAgXCRgI",
        "FwcWBhUEEwYVBRUGFgYWCBgIGAgYCRgIFwgWBhUFEwYVBhUGFgcWCBgIGAkYCRgIFwgXBhUFFAYVBRQGFQYWBxcIFwgXCBgIFgcW",
        "BhQEEwYVBRQGFQYWCBcIGAgXCRgIFwcWBhUEEwYVBRUGFgYWCBcIGAgYCRgIFwgWBhUFEwYVBhUGFgcWCBgIGAkYCRgIFwgXBhUF",
        "FAYVBRQGFQYWBxcIFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwYVBRUGFgYWCBcIGAgYCRgIFwgWBhUFEwYV",
        "BhUGFgcWCBgIGAgYCRgIFwgXBhUFFAYVBRQGFQYVBxcIFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwYVBRUG",
        "FgYWCBcIGAgYCRgIFwgWBhUFEwYVBhUGFgYWCBgIGAgYCRgIFwgXBhUFFAYVBRQGFQYVBxcIFwgXCBcHFgcWBhQEEwYVBRQGFQYW",
        "BxcIFwgXCRgIFwcWBhUEEwYVBRUGFgYWCBcIGAgYCRgIFwgWBhUFEwYVBhUGFgYWCBgIGAgYCRgIFwgXBhUFFAYVBRQGFQYVBxcI",
        "FwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwYVBRUGFgYWCBcIGAgYCRgIFwgWBhUFEwYVBhUGFgYWCBgIGAgY",
        "CRgIFwgXBhUFFAYVBRQFFQYVBxcIFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCBgIFgcWBhQEEwYVBRUGFgYWCBcIGAgXCRgI",
        "FwgWBhUEEwYVBRUGFgYWCBgIGAgYCRgIFwgXBhUFFAUVBRQFFQYVBxcHFwgXCBcHFgcWBRQEEwYVBRQGFQYWBxcIFwgXCBgIFgcW",
        "BhQEEwYVBRQGFQYWCBcIGAgXCRgIFwgWBhUEEwYVBRUGFgYWCBgIGAgYCRgIFwgXBhUFFAUVBRQFFQYVBxcHFwgXCBcHFgcWBRQE",
        "EwYVBRQGFQYWBxcIFwgXCBgIFgcWBhQEEwYVBRQGFQYWCBcIGAgXCRgIFwcWBhUEEwYVBRUGFgYWCBcIGAgYCRgIFwgWBhUFFAUU",
        "BRQFFQYVBxcHFwgXCBcHFgcWBRQEEwYVBRQGFQYWBxcIFwgXCBgIFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwYVBRUG",
        "FgYWCBcIGAgYCRgIFwgWBhUFEwUUBRQFFQYVBxcHFwcXCBcHFgcWBRQEEwYVBRQGFQYVBxcIFwgXCBcHFgcWBhQEEwYVBRQGFQYW",
        "BxcIFwgXCRgIFwcWBhUEEwYVBRUGFgYWCBcIGAgYCRgIFwgWBhUFEwUUBRQFFQYVBxcHFwcXCBcHFgcWBRQEEwYVBRQGFQYVBxcI",
        "FwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwYVBRUGFgYWCBcIGAgYCRgIFwgWBhUFEwUUBRQFFQUVBxcHFwcX",
        "CBcHFgcWBRQEEwYVBRQGFQYVBxcIFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwYVBRUGFgYWCBcIGAgYCRgI",
        "FwgWBhUFEwUUBRQFFQUVBxcHFwcXCBcHFgcWBRQEEwYVBRQFFQYVBxcIFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcW",
        "BhUEEwYVBRUGFgYWCBcIGAgXCRgIFwgWBhUFEwUUBBQFFQUVBxcHFwcXCBcHFgcWBRQEEwYVBRQFFQYVBxcHFwgXCBcHFgcWBhQE",
        "EwYVBRQGFQYWBxcIFwgXCBgIFwcWBhQEEwYVBRUGFQYWCBcIGAgXCRgIFwgWBhUFEwUUBBQFFQUVBxcHFwcXCBcHFgcWBRQEEwYV",
        "BRQFFQYVBxcHFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCBgIFgcWBhQEEwYVBRQGFQYWCBcIGAgXCRgIFwgWBhUEEwUUBBQF",
        "FQUVBxYHFwcXCBcHFgcWBRQEEwUVBRQFFQYVBxcHFwgXCBcHFgcWBRQEEwYVBRQGFQYWBxcIFwgXCBgIFgcWBhQEEwYVBRQGFQYW",
        "BxcIGAgXCRgIFwcWBhUEEwUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEwUUBRQFFQYVBxcHFwcXCBcHFgcWBRQEEwYVBRQGFQYVBxcI",
        "FwgXCBgIFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEgUUBRQFFQYVBxcHFwcX",
        "CBcHFgcWBRQEEwYVBRQGFQYVBxcIFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwUUBBQFFQUVBxYHFwcXCBcH",
        "FgcVBRQEEgUUBRQFFQUVBxcHFwcXCBcHFgcWBRQEEwYVBRQGFQYVBxcIFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcW",
        "BhUEEwUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEgUUBRQFFQUVBxcHFwcXCBcHFgcWBRQEEwYVBRQGFQYVBxcIFwgXCBcHFgcWBhQE",
        "EwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEgUUBRQFFQUVBxcHFwcXCBcHFgcWBRQEEwYV",
        "BRQFFQYVBxcHFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCRgIFwcWBhUEEwUUBBQFFQUVBxYHFwcWCBcHFgcVBRQEEgUUBBQF",
        "FQUVBxcHFwcXCBcHFgcWBRQEEwYVBRQFFQYVBxcHFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcIFwgXCBgIFwcWBhUEEwUUBBQFFAUV",
        "BxYHFwcWCBcHFgcVBRQEEgUUBBQFFQUVBxYHFwcXCBcHFgcWBRQEEwYVBRQFFQYVBxcHFwgXCBcHFgcWBhQEEwYVBRQGFQYWBxcI",
        "FwgXCBgIFgcWBhQEEwUUBBMFFAUVBxYHFwcWCBcHFgcVBRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcWBRQEEwUVBRQFFQYVBxcHFwgX",
        "CBcHFgcWBRQEEwYVBRQGFQYVBxcIFwgXCBgIFgcWBhQEEwUUBBMFFAUVBhYHFgcWCBcHFgcVBRQDEgUUBBQFFQUVBxYHFwcXCBcH",
        "FgcVBRQEEwUUBRQFFQYVBxcHFwcXCBcHFgcWBRQEEwYVBRQGFQYVBxcIFwgXCBgIFgcWBhQEEwUUBBMFFAUVBhYHFgcWCBcHFgYV",
        "BRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEgUUBRQFFQUVBxcHFwcXCBcHFgcWBRQEEwYVBRQGFQYVBxcIFwgXCBcHFgcWBhQE",
        "EwUUBBMFFAUVBhYHFgcWCBcHFgYVBRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEgUUBRQFFQUVBxcHFwcXCBcHFgcWBRQEEwYV",
        "BRQGFQYVBxcIFwgXCBcHFgcWBhQEEwUUBBMFFAUVBhYHFgcWCBcHFgYVBRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEgUUBRQF",
        "FQUVBxcHFwcXCBcHFgcWBRQEEwYVBRQFFQYVBxcHFwgXCBcHFgcWBhQEEwUUBBMFFAUVBhYHFgcWCBcHFgYVBRQDEgUUBBQFFQUV",
        "BxYHFwcXCBcHFgcVBRQEEgUUBRQFFQUVBxcHFwcXCBcHFgcWBRQEEwYVBRQFFQYVBxcHFwgXCBcHFgcWBhQEEwUUBBMFFAUVBhYH",
        "FgcWCBcHFgYVBRQDEgUUBBQFFAUVBxYHFwcWCBcHFgcVBRQEEgUUBBQFFQUVBxcHFwcXCBcHFgcWBRQEEwYVBRQFFQYVBxcHFwgX",
        "CBcHFgcWBhQEEwUUBBMFFAUVBhYHFgcWBxcHFgYVBRQDEgUUBBMFFAUVBxYHFwcWCBcHFgcVBRQEEgUUBBQFFQUVBxYHFwcXCBcH",
        "FgcWBRQEEwYVBRQFFQYVBxcHFwgXCBcHFgcWBhQEEwUUBBMFFAUUBhYHFgcWBxcHFQYVBRMDEgUUBBMFFAUVBhYHFgcWCBcHFgcV",
        "BRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcWBRQEEwUUBRQFFQYVBxcHFwcXCBcHFgcWBRQEEwUUBBMFFAUUBhYHFgcWBxcHFQYVBRMD",
        "EgUUBBMFFAUVBhYHFgcWCBcHFgcVBRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcWBRQEEwUUBRQFFQUVBxcHFwcXCBcHFgcWBRQEEwUU",
        "BBMFFAUUBhYHFgcWBxcHFQYVBRMDEgUUBBMFFAUVBhYHFgcWCBcHFgYVBRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEwUUBRQF",
        "FQUVBxcHFwcXCBcHFgcWBRQEEwUUBBMFFAUUBhYHFgcWBxYGFQYVBRMDEgUUBBMFFAUVBhYHFgcWCBcHFgYVBRQDEgUUBBQFFQUV",
        "BxYHFwcXCBcHFgcVBRQEEgUUBRQFFQUVBxcHFwcXCBcHFgcWBRQEEwUUBBMFFAUUBhYHFgcWBxYGFQYVBRMDEgUUBBMFFAUVBhYH",
        "FgcWCBcHFgYVBRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEgUUBRQFFQUVBxcHFwcXCBcHFgcWBRQEEwUUBBMEFAUUBhYGFgcW",
        "BxYGFQYVBRMDEgUUBBMFFAUVBhYHFgcWCBcHFgYVBRQDEgUUBBQFFAUVBxYHFwcWCBcHFgcVBRQEEgUUBRQFFQUVBxcHFwcXCBcH",
        "FgcWBRQEEwUUBBMEFAUUBhYGFgcWBxYGFQYVBRMDEgUUBBMFFAUVBhYHFgcWBxcHFgYVBRQDEgUUBBQFFAUVBxYHFwcWCBcHFgcV",
        "BRQEEgUUBBQFFQUVBxYHFwcXCBcHFgcWBRQEEwUUBBMEFAUUBhYGFgcWBxYGFQYVBRMDEgUUBBMFFAUVBhYHFgcWBxcHFgYVBRQD",
        "EgUUBBMFFAUVBhYHFwcWCBcHFgcVBRQEEgUUBBQFFQUVBxYHFwcXCBcHFgcWBRQEEwUUBBMEFAUUBhYGFgcWBxYGFQYVBRMDEgUU",
        "BBMFFAUUBhYHFgcWBxcHFQYVBRQDEgUUBBMFFAUVBhYHFgcWCBcHFgcVBRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcWBRQEEwQTBBME",
        "FAUUBhYGFgYWBxYGFQYVBBMDEgUUBBMFFAUUBhYHFgcWBxcHFQYVBRMDEgUUBBMFFAUVBhYHFgcWCBcHFgcVBRQDEgUUBBQFFQUV",
        "BxYHFwcXCBcHFgcWBRQEEwQTBBMEFAQUBhYGFgYWBxYGFQYVBBMDEgUUBBMFFAUUBhYHFgcWBxcHFQYVBRMDEgUUBBMFFAUVBhYH",
        "FgcWCBcHFgYVBRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEwQTBBMEFAQUBhYGFgYWBxYGFQYVBBMDEgUUBBMFFAUUBhYHFgcW",
        "BxYGFQYVBRMDEgUUBBMFFAUVBhYHFgcWCBcHFgYVBRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcVBRQEEgQTBBMEFAQUBhYGFgYWBxYG",
        "FQYVBBMDEgUUBBMFFAUUBhYGFgcWBxYGFQYVBRMDEgUUBBMFFAUVBhYHFgcWCBcHFgYVBRQDEgUUBBQFFQUVBxYHFwcXCBcHFgcV",
        "BRQEEgUUBRQFFQUVBxcHFwcXCBcHFgcW",
    ]

    static let solarTermDays: [UInt8] = {
        guard let data = Data(base64Encoded: solarTermDaysBase64Chunks.joined()) else { return [] }
        return [UInt8](data)
    }()

    /// Solar terms in calendar order starting with 小寒 (early January).
    static let solarTermNames: [String] = [
        "小寒", "大寒", "立春", "雨水", "惊蛰", "春分", "清明", "谷雨",
        "立夏", "小满", "芒种", "夏至", "小暑", "大暑", "立秋", "处暑",
        "白露", "秋分", "寒露", "霜降", "立冬", "小雪", "大雪", "冬至",
    ]

    /// Gregorian month (1...12) for each entry in `solarTermNames`.
    static let solarTermMonths: [Int] = [
        1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
        7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12,
    ]

    static let lunarMonthNames: [String] = ["正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"]
    static let heavenlyStems: [String] = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
    static let earthlyBranches: [String] = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
    static let zodiacAnimals: [String] = ["鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪"]

    /// 初一...三十
    static let lunarDayNames: [String] = {
        let digits = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
        return (1...30).map { day in
            switch day {
            case 1...9: return "初" + digits[day - 1]
            case 10: return "初十"
            case 11...19: return "十" + digits[day - 11]
            case 20: return "二十"
            case 21...29: return "廿" + digits[day - 21]
            default: return "三十"
            }
        }
    }()
}
