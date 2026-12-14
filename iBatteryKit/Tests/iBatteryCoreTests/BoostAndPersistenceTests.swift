// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import XCTest
@testable import iBatteryCore

final class BoostStateMachineTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let half = BatteryStatus(percentage: 60, isPluggedIn: true, isCharging: true)
    let full = BatteryStatus(percentage: 100, isPluggedIn: true, isCharging: false)

    func testLifecycle() {
        var m = BoostStateMachine()
        XCTAssertEqual(m.requestStart(battery: half, canControl: true, now: now), .started)
        XCTAssertEqual(m.phase, .starting(requestedAt: now))
        XCTAssertNil(m.persistedActiveSince, "Unconfirmed Boost is not persisted")
        XCTAssertTrue(m.confirmStarted())
        XCTAssertEqual(m.phase, .active(since: now))
        XCTAssertEqual(m.evaluate(battery: half), nil)
        XCTAssertEqual(m.evaluate(battery: full), .completed)
        XCTAssertEqual(m.evaluate(battery: full), nil, "Completion is idempotent")
        XCTAssertEqual(m.phase, .inactive)
    }

    func testRejections() {
        var m = BoostStateMachine()
        XCTAssertEqual(m.requestStart(battery: full, canControl: true, now: now), .rejected(.alreadyFull))
        XCTAssertEqual(m.requestStart(battery: half, canControl: false, now: now), .rejected(.controlUnavailable))
        XCTAssertEqual(m.requestStart(battery: nil, canControl: true, now: now), .rejected(.batteryUnavailable))
        _ = m.requestStart(battery: half, canControl: true, now: now)
        XCTAssertEqual(m.requestStart(battery: half, canControl: true, now: now), .rejected(.alreadyEngaged))
    }

    func testFullyChargedFlagCountsAsFull() {
        var m = BoostStateMachine()
        _ = m.requestStart(battery: half, canControl: true, now: now)
        m.confirmStarted()
        XCTAssertEqual(m.evaluate(battery: BatteryStatus(percentage: 99, isPluggedIn: true, isCharging: false, isFullyCharged: true)), .completed)
    }

    func testStartFailedAndCancel() {
        var m = BoostStateMachine()
        _ = m.requestStart(battery: half, canControl: true, now: now)
        XCTAssertTrue(m.startFailed())
        XCTAssertEqual(m.phase, .inactive)
        XCTAssertFalse(m.cancel())
        _ = m.requestStart(battery: half, canControl: true, now: now)
        m.confirmStarted()
        XCTAssertFalse(m.startFailed(), "Only a starting Boost can fail to start")
        XCTAssertTrue(m.cancel())
    }

    func testRestoreRequiresReconfirmation() {
        var m = BoostStateMachine()
        m.restore(activeSince: now)
        XCTAssertEqual(m.phase, .starting(requestedAt: now))
        XCTAssertTrue(m.phase.isEngaged)
        XCTAssertFalse(m.phase.isActive)
        m.restore(activeSince: nil)
        XCTAssertEqual(m.phase, .inactive)
    }
}

final class SettingsStoreTests: XCTestCase {
    func testDefaults() {
        let s = SettingsStore(storage: InMemoryStorage()).load()
        XCTAssertEqual(s.defaultLimit, 80)
        XCTAssertEqual(s.language, .system)
        XCTAssertFalse(s.hardwareControlEnabled)
        XCTAssertTrue(s.rules.isEmpty)
    }

    func testRoundTrip() {
        let storage = InMemoryStorage()
        let store = SettingsStore(storage: storage)
        let settings = UserSettings(defaultLimit: 60, rules: [.saturdayMorning()], boostActiveSince: Date(timeIntervalSince1970: 42),
                                    language: .japanese, launchAtLogin: true, hardwareControlEnabled: true)
        store.save(settings)
        XCTAssertEqual(store.load(), settings)
    }

    func testUnchangedSaveSkipsWrite() {
        let storage = InMemoryStorage()
        let store = SettingsStore(storage: storage)
        store.save(UserSettings(defaultLimit: 60))
        store.save(UserSettings(defaultLimit: 60))
        XCTAssertEqual(storage.writeCount, 1)
    }

    func testCorruptDataFallsBackAndIsPreserved() {
        let storage = InMemoryStorage()
        let garbage = Data("not json".utf8)
        storage.setData(garbage, forKey: SettingsStore.settingsKey)
        let s = SettingsStore(storage: storage).load()
        XCTAssertEqual(s, UserSettings())
        XCTAssertEqual(storage.data(forKey: SettingsStore.corruptBackupKey), garbage)
    }

    func testTolerantDecodingOfPartialAndInvalidValues() throws {
        let json = #"{"defaultLimit": 20, "language": "fr", "futureField": true}"#
        let s = try JSONDecoder().decode(UserSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.defaultLimit, 80, "Out-of-range limit falls back to default")
        XCTAssertEqual(s.language, .system, "Unknown language falls back to system")
    }
}
