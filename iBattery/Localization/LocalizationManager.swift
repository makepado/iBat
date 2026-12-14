// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import Observation
import iBatteryCore

/// Manages active language resolution and locale-aware formatting across the UI.
///
/// Uses `LocalizedStringResource` backed by `Localizable.xcstrings` so every
/// custom SwiftUI view updates immediately when the user switches languages.
@MainActor
@Observable
public final class LocalizationManager {
    public var language: AppLanguage

    private let baseBundle: Bundle

    public init(language: AppLanguage = .system, bundle: Bundle = .main) {
        self.language = language
        self.baseBundle = bundle
    }

    public var effectiveLocale: Locale {
        switch language {
        case .system: return .autoupdatingCurrent
        case .english: return Locale(identifier: "en")
        case .korean: return Locale(identifier: "ko")
        case .japanese: return Locale(identifier: "ja")
        }
    }

    public var effectiveCalendar: Calendar {
        var calendar = Calendar.autoupdatingCurrent
        calendar.locale = effectiveLocale
        return calendar
    }

    public func text(_ key: StaticString, defaultValue: String.LocalizationValue) -> String {
        let resource = LocalizedStringResource(
            key,
            defaultValue: defaultValue,
            table: "Localizable",
            locale: effectiveLocale,
            bundle: .atURL(baseBundle.bundleURL)
        )
        let localized = String(localized: resource)
        let keyString = String(describing: key)
        if localized != keyString {
            return localized
        }
        if let code = explicitLanguageCode,
           let path = baseBundle.path(forResource: code, ofType: "lproj"),
           let lproj = Bundle(path: path) {
            let fallback = lproj.localizedString(forKey: keyString, value: nil, table: "Localizable")
            if fallback != keyString {
                return fallback
            }
        }
        return localized
    }

    public func format(_ key: StaticString, defaultValue: String.LocalizationValue, _ arguments: CVarArg...) -> String {
        let template = text(key, defaultValue: defaultValue)
        return String(format: template, locale: effectiveLocale, arguments: arguments)
    }

    public func shortWeekdaySymbol(for weekday: Weekday) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = effectiveLocale
        let index = weekday.rawValue - 1
        let symbols = calendar.shortWeekdaySymbols
        guard symbols.indices.contains(index) else { return "" }
        return symbols[index]
    }

    public func weekdayList(_ weekdays: Set<Weekday>) -> String {
        let ordered = Weekday.ordered(for: effectiveCalendar).filter { weekdays.contains($0) }
        return ordered.map { shortWeekdaySymbol(for: $0) }.joined(separator: ", ")
    }

    public func formatTimeOfDay(_ time: TimeOfDay) -> String {
        var components = DateComponents()
        components.year = 2026
        components.month = 1
        components.day = 1
        components.hour = time.hour
        components.minute = time.minute
        let date = effectiveCalendar.date(from: components) ?? Date()
        return date.formatted(Date.FormatStyle(date: .none, time: .shortened).locale(effectiveLocale))
    }

    public func formatWeekdayAndTime(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle()
                .weekday(.abbreviated)
                .hour()
                .minute()
                .locale(effectiveLocale)
        )
    }

    public func formatTimeOnly(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .none, time: .shortened).locale(effectiveLocale))
    }

    private var explicitLanguageCode: String? {
        switch language {
        case .system: return nil
        case .english: return "en"
        case .korean: return "ko"
        case .japanese: return "ja"
        }
    }
}
