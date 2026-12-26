import Foundation

/// Native-language full and compact grid names for regional and traditional holidays.
///
/// Shared global holidays (e.g. New Year's Day, Christmas, Valentine's Day, Halloween, Easter,
/// Labor Day) intentionally follow the active app UI language when `HolidayNameStyle.native` is
/// selected, while each country's own traditional and national holidays stay in their native script
/// (or readable Romanization for Korean and Thai).
enum HolidayNativeNames {
    static let globalCanonicalIDs: Set<String> = [
        "new_year",
        "valentines",
        "mothers_day",
        "fathers_day",
        "halloween",
        "christmas_eve",
        "christmas",
        "new_years_eve",
        "good_friday",
        "easter",
        "easter_monday",
        "labour_day",
    ]

    /// Returns `(fullName, shortName)` in the region's native display language, or `nil` to fall
    /// back to the English definition (used directly for English-speaking / English-official regions).
    static func nativePair(
        region: HolidayRegion,
        canonicalID: String
    ) -> (name: String, shortName: String)? {
        switch region {
        case .cn:
            return cnTable[canonicalID]
        case .hk:
            return hkTable[canonicalID]
        case .tw:
            return twTable[canonicalID]
        case .jp:
            return jpTable[canonicalID]
        case .kr:
            return krTable[canonicalID]
        case .th:
            return thTable[canonicalID]
        case .vn:
            return vnTable[canonicalID]
        case .fr:
            return frTable[canonicalID]
        case .de:
            return deTable[canonicalID]
        case .it:
            return itTable[canonicalID]
        case .mx:
            return mxTable[canonicalID]
        case .br:
            return brTable[canonicalID]
        case .us, .ca, .gb, .au, .sg, .in, .ae:
            return nil
        }
    }

    // Mainland China — Simplified Chinese
    private static let cnTable: [String: (String, String)] = [
        "lunar_new_year_eve": ("除夕", "除夕"),
        "lunar_new_year": ("春节", "春节"),
        "lantern_festival": ("元宵节", "元宵"),
        "qingming": ("清明节", "清明"),
        "dragon_boat": ("端午节", "端午"),
        "qixi": ("七夕节", "七夕"),
        "mid_autumn": ("中秋节", "中秋"),
        "cn_national_day": ("国庆节", "国庆"),
        "double_ninth": ("重阳节", "重阳"),
        "laba": ("腊八节", "腊八"),
        "little_new_year": ("小年", "小年"),
    ]

    // Hong Kong — Traditional Chinese
    private static let hkTable: [String: (String, String)] = [
        "lunar_new_year": ("農曆新年", "春節"),
        "qingming": ("清明節", "清明"),
        "buddha_birthday": ("佛誕", "佛誕"),
        "dragon_boat": ("端午節", "端午"),
        "hksar_day": ("香港回歸紀念日", "回歸日"),
        "mid_autumn": ("中秋節", "中秋"),
        "cn_national_day": ("國慶日", "國慶"),
        "double_ninth": ("重陽節", "重陽"),
        "boxing_day": ("節禮日", "節禮日"),
    ]

    // Taiwan — Traditional Chinese
    private static let twTable: [String: (String, String)] = [
        "lunar_new_year_eve": ("除夕", "除夕"),
        "lunar_new_year": ("春節", "春節"),
        "lantern_festival": ("元宵節", "元宵"),
        "tw_peace_day": ("和平紀念日", "二二八"),
        "tw_childrens_day": ("兒童節", "兒童節"),
        "qingming": ("清明節", "清明"),
        "dragon_boat": ("端午節", "端午"),
        "mid_autumn": ("中秋節", "中秋"),
        "tw_double_tenth": ("雙十節", "雙十節"),
    ]

    // Japan — Japanese
    private static let jpTable: [String: (String, String)] = [
        "jp_coming_of_age": ("成人の日", "成人の日"),
        "jp_foundation": ("建国記念の日", "建国日"),
        "jp_emperors_birthday": ("天皇誕生日", "天皇誕"),
        "jp_hinamatsuri": ("ひな祭り", "雛祭"),
        "jp_vernal_equinox": ("春分の日", "春分"),
        "jp_showa": ("昭和の日", "昭和"),
        "jp_constitution": ("憲法記念日", "憲法"),
        "jp_childrens_day": ("こどもの日", "子供の日"),
        "jp_tanabata": ("七夕", "七夕"),
        "jp_marine_day": ("海の日", "海の日"),
        "jp_mountain_day": ("山の日", "山の日"),
        "jp_obon": ("お盆", "お盆"),
        "jp_respect_aged": ("敬老の日", "敬老"),
        "jp_autumnal_equinox": ("秋分の日", "秋分"),
        "jp_culture_day": ("文化の日", "文化"),
        "jp_labor_thanksgiving": ("勤労感謝の日", "勤労感謝"),
    ]

    // South Korea — Readable Romanization
    private static let krTable: [String: (String, String)] = [
        "lunar_new_year": ("Seollal", "Seollal"),
        "kr_march_1": ("Samiljeol", "Samiljeol"),
        "kr_childrens_day": ("Eorininal", "Children"),
        "buddha_birthday": ("Buddha's Birthday", "Buddha"),
        "kr_memorial": ("Hyeonchungil", "Memorial"),
        "kr_liberation": ("Gwangbokjeol", "Liberat."),
        "mid_autumn": ("Chuseok", "Chuseok"),
        "kr_foundation": ("Gaecheonjeol", "Found. D"),
        "kr_hangul": ("Hangul Day", "Hangul"),
    ]

    // Thailand — Readable Romanization
    private static let thTable: [String: (String, String)] = [
        "th_chakri": ("Chakri Day", "Chakri"),
        "th_songkran": ("Songkran", "Songkran"),
        "vesak": ("Visakha Bucha", "Vesak"),
        "th_kings_birthday": ("King's Birthday", "King BD"),
        "th_mothers_day": ("Mother's Day", "Mother's"),
        "th_loy_krathong": ("Loy Krathong", "Krathong"),
        "th_national_day": ("National Day", "TH Nat."),
    ]

    // Vietnam — Native Vietnamese
    private static let vnTable: [String: (String, String)] = [
        "lunar_new_year_eve": ("Giao Thừa", "Giao Thừa"),
        "lunar_new_year": ("Tết Nguyên Đán", "Tết"),
        "vn_hung_kings": ("Giỗ Tổ Hùng Vương", "Hùng V."),
        "vn_reunification": ("Ngày Giải phóng", "30/4"),
        "vn_national_day": ("Quốc Khánh", "Quốc Kh."),
        "mid_autumn": ("Tết Trung Thu", "Trung Thu"),
    ]

    // France — Native French
    private static let frTable: [String: (String, String)] = [
        "fr_victory": ("Victoire 1945", "8 Mai"),
        "ascension_day": ("Ascension", "Ascens."),
        "whit_monday": ("Lundi de Pentecôte", "Pentec."),
        "fr_bastille": ("14 Juillet", "14 Juil."),
        "assumption_day": ("Assomption", "Assomp."),
        "all_saints": ("Toussaint", "Toussaint"),
        "fr_armistice": ("Armistice", "11 Nov."),
    ]

    // Germany — Native German
    private static let deTable: [String: (String, String)] = [
        "ascension_day": ("Christi Himmelfahrt", "Himmelf."),
        "whit_monday": ("Pfingstmontag", "Pfingsten"),
        "de_unity": ("Tag der Deutschen Einheit", "Einheit"),
        "boxing_day": ("2. Weihnachtstag", "Weihn. 2"),
    ]

    // Italy — Native Italian
    private static let itTable: [String: (String, String)] = [
        "epiphany": ("Epifania", "Epifania"),
        "it_liberation": ("Festa della Liberazione", "25 Aprile"),
        "it_republic": ("Festa della Repubblica", "2 Giugno"),
        "assumption_day": ("Ferragosto", "Ferrag."),
        "all_saints": ("Ognissanti", "Ogniss."),
        "boxing_day": ("Santo Stefano", "S. Stef."),
    ]

    // Mexico — Native Spanish
    private static let mxTable: [String: (String, String)] = [
        "mx_constitution": ("Día de la Constitución", "Const."),
        "mx_benito_juarez": ("Natalicio de Benito Juárez", "Juárez"),
        "mx_cinco_de_mayo": ("Cinco de Mayo", "5 de Mayo"),
        "mx_independence": ("Día de la Independencia", "16 Sept."),
        "mx_day_of_dead": ("Día de Muertos", "Muertos"),
        "mx_revolution": ("Día de la Revolución", "Revol."),
    ]

    // Brazil — Native Portuguese
    private static let brTable: [String: (String, String)] = [
        "br_carnival": ("Carnaval", "Carnaval"),
        "br_tiradentes": ("Tiradentes", "Tiraden."),
        "br_independence": ("Independência", "7 Set."),
        "br_aparecida": ("Nossa Sra. Aparecida", "Aparec."),
        "br_republic": ("Proclamação da República", "Repúbl."),
    ]
}
