// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import XCTest

final class LocalizationCompletenessTests: XCTestCase {
    private static let requiredLocales = ["en", "ko", "ja"]

    func testAllCatalogKeysHaveEnglishKoreanAndJapaneseTranslations() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let catalogURL = repoRoot.appendingPathComponent("iBattery/Localization/Localizable.xcstrings")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: catalogURL.path), "String catalog not present at expected relative path")

        let data = try Data(contentsOf: catalogURL)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["sourceLanguage"] as? String, "en")

        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])
        XCTAssertGreaterThanOrEqual(strings.count, 50)

        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: [String: Any]], "Missing localizations for \(key)")
            var placeholdersByLocale: [String: [String]] = [:]

            for locale in Self.requiredLocales {
                let localeEntry = try XCTUnwrap(localizations[locale], "Missing \(locale) translation for \(key)")
                let unit = try XCTUnwrap(localeEntry["stringUnit"] as? [String: Any], "Missing stringUnit for \(key).\(locale)")
                XCTAssertEqual(unit["state"] as? String, "translated", "Key \(key).\(locale) is not marked translated")
                let value = try XCTUnwrap(unit["value"] as? String, "Missing value for \(key).\(locale)")
                XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty value for \(key).\(locale)")
                placeholdersByLocale[locale] = extractPlaceholders(from: value)
            }

            let englishPlaceholders = placeholdersByLocale["en"]
            XCTAssertEqual(placeholdersByLocale["ko"], englishPlaceholders, "Korean placeholder mismatch for \(key)")
            XCTAssertEqual(placeholdersByLocale["ja"], englishPlaceholders, "Japanese placeholder mismatch for \(key)")
        }

        let l10nURL = repoRoot.appendingPathComponent("iBattery/Localization/L10n.swift")
        if FileManager.default.fileExists(atPath: l10nURL.path) {
            let l10nSource = try String(contentsOf: l10nURL, encoding: .utf8)
            let referenced = extractReferencedKeys(from: l10nSource)
            for key in referenced {
                XCTAssertNotNil(strings[key], "L10n key '\(key)' missing from Localizable.xcstrings")
            }
            for key in strings.keys {
                XCTAssertTrue(referenced.contains(key), "Catalog key '\(key)' is not referenced in L10n.swift")
            }
        }
    }

    private func extractPlaceholders(from value: String) -> [String] {
        let pattern = #"%(%|(?:\d+\$)?[-+ #0]*(?:\d+)?(?:\.\d+)?(?:ll|l|hh|h|z|t|j)?[diuoxXfFeEgGaAcsp@])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        let tokens = regex.matches(in: value, range: range).compactMap { match -> String? in
            guard let r = Range(match.range, in: value) else { return nil }
            let token = String(value[r])
            return token == "%%" ? nil : token
        }
        return tokens.contains(where: { $0.contains("$") }) ? tokens.sorted() : tokens
    }

    private func extractReferencedKeys(from source: String) -> Set<String> {
        let pattern = #"\bm\.(?:text|format)\(\s*"([^"]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var keys: Set<String> = []
        for match in regex.matches(in: source, range: range) {
            if let r = Range(match.range(at: 1), in: source) {
                keys.insert(String(source[r]))
            }
        }
        return keys
    }
}
