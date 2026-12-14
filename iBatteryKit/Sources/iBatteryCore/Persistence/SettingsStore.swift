// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

/// Language preference. Raw values are BCP-47 codes used for bundle lookup.
public enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case system
    case english = "en"
    case korean = "ko"
    case japanese = "ja"
}

/// Everything iBattery persists. Stored as one JSON document so that a write
/// is all-or-nothing and the user's intent is always internally consistent.
public struct UserSettings: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    public static let limitRange = 50...100
    public static let defaultChargeLimit = 80

    public var schemaVersion: Int
    public var defaultLimit: Int
    public var rules: [ScheduleRule]
    /// Start date of a hardware-confirmed Boost, or nil.
    public var boostActiveSince: Date?
    public var language: AppLanguage
    public var launchAtLogin: Bool
    /// Whether the user opted in to hardware charge control.
    public var hardwareControlEnabled: Bool

    public init(defaultLimit: Int = UserSettings.defaultChargeLimit,
                rules: [ScheduleRule] = [],
                boostActiveSince: Date? = nil,
                language: AppLanguage = .system,
                launchAtLogin: Bool = false,
                hardwareControlEnabled: Bool = false) {
        self.schemaVersion = Self.currentSchemaVersion
        self.defaultLimit = defaultLimit
        self.rules = rules
        self.boostActiveSince = boostActiveSince
        self.language = language
        self.launchAtLogin = launchAtLogin
        self.hardwareControlEnabled = hardwareControlEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, defaultLimit, rules, boostActiveSince, language, launchAtLogin, hardwareControlEnabled
    }

    /// Tolerant decoding: missing or unknown values fall back to defaults so
    /// that settings survive upgrades and downgrades.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = UserSettings()
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? Self.currentSchemaVersion
        let limit = (try? c.decodeIfPresent(Int.self, forKey: .defaultLimit)) ?? defaults.defaultLimit
        defaultLimit = Self.limitRange.contains(limit) ? limit : defaults.defaultLimit
        rules = (try? c.decodeIfPresent([ScheduleRule].self, forKey: .rules)) ?? []
        boostActiveSince = try? c.decodeIfPresent(Date.self, forKey: .boostActiveSince)
        language = (try? c.decodeIfPresent(AppLanguage.self, forKey: .language)) ?? .system
        launchAtLogin = (try? c.decodeIfPresent(Bool.self, forKey: .launchAtLogin)) ?? false
        hardwareControlEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .hardwareControlEnabled)) ?? false
    }
}

/// Minimal key-value persistence abstraction (UserDefaults in the app,
/// in-memory in tests).
public protocol KeyValueStoring: AnyObject {
    func data(forKey key: String) -> Data?
    func setData(_ data: Data?, forKey key: String)
}

public final class UserDefaultsStorage: KeyValueStoring {
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }
    public func data(forKey key: String) -> Data? { defaults.data(forKey: key) }
    public func setData(_ data: Data?, forKey key: String) {
        if let data { defaults.set(data, forKey: key) } else { defaults.removeObject(forKey: key) }
    }
}

public final class InMemoryStorage: KeyValueStoring {
    public private(set) var values: [String: Data] = [:]
    public private(set) var writeCount = 0
    public init() {}
    public func data(forKey key: String) -> Data? { values[key] }
    public func setData(_ data: Data?, forKey key: String) {
        writeCount += 1
        values[key] = data
    }
}

/// Loads and saves `UserSettings`.
public final class SettingsStore {
    public static let settingsKey = "iBattery.settings.v1"
    public static let corruptBackupKey = "iBattery.settings.corrupt"

    private let storage: KeyValueStoring
    private let encoder: JSONEncoder
    private let decoder = JSONDecoder()

    public init(storage: KeyValueStoring) {
        self.storage = storage
        encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
    }

    /// Loads settings. Undecodable data is preserved under a backup key
    /// (for diagnostics) and defaults are returned.
    public func load() -> UserSettings {
        guard let data = storage.data(forKey: Self.settingsKey) else { return UserSettings() }
        do {
            return try decoder.decode(UserSettings.self, from: data)
        } catch {
            storage.setData(data, forKey: Self.corruptBackupKey)
            return UserSettings()
        }
    }

    /// Saves settings. Writes are skipped when nothing changed.
    public func save(_ settings: UserSettings) {
        guard let data = try? encoder.encode(settings) else { return }
        if storage.data(forKey: Self.settingsKey) == data { return }
        storage.setData(data, forKey: Self.settingsKey)
    }
}
