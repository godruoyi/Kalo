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
        guard current != "en" else { return en }
        return tables[current]?[en] ?? en
    }

    static func f(_ en: String, _ args: CVarArg...) -> String {
        String(format: t(en), arguments: args)
    }
}
