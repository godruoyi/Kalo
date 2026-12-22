#!/usr/bin/env swift
import Foundation

// Verifies that every English key referenced via L.t("...") / L.f("...") under Sources/Kalo
// has a corresponding translation in Locales/ZH.swift. Exits with code 1 if any key is missing.

let fm = FileManager.default
let sourcesRoot = URL(fileURLWithPath: "Sources/Kalo")
let zhFile = sourcesRoot.appendingPathComponent("Locales/ZH.swift")

func allSwiftFiles(under root: URL) -> [URL] {
    var result: [URL] = []
    guard let en = fm.enumerator(at: root, includingPropertiesForKeys: nil) else { return result }
    for case let url as URL in en {
        if url.pathExtension == "swift", !url.path.contains("/Locales/") {
            result.append(url)
        }
    }
    return result
}

func extractMatches(pattern: String, in text: String) -> [String] {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    let range = NSRange(text.startIndex..., in: text)
    return regex.matches(in: text, range: range).compactMap { m in
        guard m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }
}

var usedKeys = Set<String>()
for file in allSwiftFiles(under: sourcesRoot) {
    guard let content = try? String(contentsOf: file, encoding: .utf8) else { continue }
    for key in extractMatches(pattern: #"L\.[tf]\(\s*"((?:[^"\\]|\\.)*)""#, in: content) {
        usedKeys.insert(key)
    }
}

guard let zhContent = try? String(contentsOf: zhFile, encoding: .utf8) else {
    fputs("✗ Unable to read \(zhFile.path)\n", stderr)
    exit(1)
}

let zhKeys = Set(extractMatches(pattern: #"^\s*"((?:[^"\\]|\\.)*)"\s*:"#, in: zhContent.replacingOccurrences(of: "\r\n", with: "\n")))

// Also support multiline scan properly with anchorsMatchLines
func extractTableKeys(in text: String) -> Set<String> {
    guard let regex = try? NSRegularExpression(pattern: #"^\s*"((?:[^"\\]|\\.)*)"\s*:"#, options: [.anchorsMatchLines]) else {
        return []
    }
    let range = NSRange(text.startIndex..., in: text)
    return Set(regex.matches(in: text, range: range).compactMap { m in
        guard m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    })
}

let tableKeys = extractTableKeys(in: zhContent)
let missing = usedKeys.subtracting(tableKeys).sorted()

if !missing.isEmpty {
    fputs("✗ Locales/ZH.swift is missing \(missing.count) translation(s):\n", stderr)
    for k in missing {
        fputs("   - \"\(k)\"\n", stderr)
    }
    exit(1)
}

print("✓ i18n check passed (\(usedKeys.count) keys used, \(tableKeys.count) entries in ZH table)")
