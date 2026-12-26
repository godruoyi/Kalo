import Foundation

enum L {
    static var current: String = "en"

    static let languages: [(id: String, name: String)] = [
        ("en", "English"),
        ("zh-Hans", "简体中文"),
    ]

    private static let tables: [String: [String: String]] = [
        "zh-Hans": zhTable,
    ]

    static func t(_ en: String) -> String {
        t(en, language: current)
    }

    static func t(_ en: String, language: String) -> String {
        guard language != "en" else { return en }
        return tables[language]?[en] ?? en
    }

    static func f(_ en: String, _ args: CVarArg...) -> String {
        String(format: t(en), arguments: args)
    }
}
