// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import XCTest
@testable import iBatteryCore

@MainActor
final class ChargingCoordinatorTests: XCTestCase {
    // Monday 2026-12-14 09:00 in Seoul.
    let monday = TestTime.date(2026, 12, 14, 9)

    private func makeCoordinator(storage: InMemoryStorage = InMemoryStorage(),
                                 settings: UserSettings? = nil,
                                 mock: MockBatteryController? = nil,
                                 clock: ManualClock? = nil,
                                 calendar: Calendar = TestTime.calendar()) -> (ChargingCoordinator, MockBatteryController, ManualClock, InMemoryStorage) {
        let clock = clock ?? ManualClock(now: monday)
        let store = SettingsStore(storage: storage)
        if let settings { store.save(settings) }
        let mock = mock ?? MockBatteryController(clock: clock)
        let coordinator = ChargingCoordinator(hardware: mock, store: store, clock: clock, scheduler: clock, calendar: { calendar })
        return (coordinator, mock, clock, storage)
    }

    private func started(_ tuple: (ChargingCoordinator, MockBatteryController, ManualClock, InMemoryStorage)) async -> (ChargingCoordinator, MockBatteryController, ManualClock, InMemoryStorage) {
        await tuple.0.start()
        await tuple.0.waitForIdle()
        return tuple
    }

    // MARK: Default policies

    func testDefault80AppliedAndConfirmed() async {
        let (c, mock, _, _) = await started(makeCoordinator())
        XCTAssertEqual(c.state.policy.requestedLimit, 80)
        XCTAssertEqual(c.state.hardware.confirmedLimit, 80)
        XCTAssertEqual(mock.setLimitCalls, [80])
    }

    func testDefault60Applied() async {
        let (c, mock, _, _) = await started(makeCoordinator(settings: UserSettings(defaultLimit: 60)))
        XCTAssertEqual(c.state.hardware.confirmedLimit, 60)
        XCTAssertEqual(mock.setLimitCalls, [60])
    }

    func testChangingDefaultLimitWritesOnce() async {
        let (c, mock, _, storage) = await started(makeCoordinator())
        c.setDefaultLimit(60)
        await c.waitForIdle()
        c.setDefaultLimit(60)
        await c.waitForIdle()
        XCTAssertEqual(mock.setLimitCalls, [80, 60])
        XCTAssertEqual(SettingsStore(storage: storage).load().defaultLimit, 60)
    }

    func testBatteryChangesDoNotCauseWrites() async {
        let (c, mock, _, _) = await started(makeCoordinator())
        for p in [61, 62, 63, 70, 79, 80] {
            mock.simulate(BatteryStatus(percentage: p, isPluggedIn: true, isCharging: true))
        }
        await c.waitForIdle()
        XCTAssertEqual(mock.setLimitCalls, [80], "Only limit changes cause writes")
        XCTAssertEqual(c.state.battery?.percentage, 80)
    }

    // MARK: Boost

    func testBoostActivationRequiresHardwareConfirmation() async {
        let (c, mock, _, storage) = await started(makeCoordinator(settings: UserSettings(defaultLimit: 60)))
        XCTAssertEqual(c.startBoost(), .started)
        if case .starting = c.state.boost {} else { XCTFail("Boost must be 'starting' until hardware confirms") }
        await c.waitForIdle()
        XCTAssertTrue(c.state.boost.isActive)
        XCTAssertEqual(c.state.hardware.confirmedLimit, 100)
        XCTAssertEqual(mock.setLimitCalls, [60, 100])
        XCTAssertNotNil(SettingsStore(storage: storage).load().boostActiveSince)
    }

    func testBoostReaching100RestoresPreviousLimitWithoutDischarge() async {
        let (c, mock, _, storage) = await started(makeCoordinator(settings: UserSettings(defaultLimit: 60)))
        var events: [CoordinatorEvent] = []
        c.onEvent = { events.append($0) }
        c.startBoost()
        await c.waitForIdle()

        mock.simulate(BatteryStatus(percentage: 99, isPluggedIn: true, isCharging: true))
        await c.waitForIdle()
        XCTAssertTrue(c.state.boost.isActive)

        mock.simulate(BatteryStatus(percentage: 100, isPluggedIn: true, isCharging: false, isFullyCharged: true))
        await c.waitForIdle()
        XCTAssertEqual(c.state.boost, .inactive)
        XCTAssertEqual(c.state.policy.source, .defaultLimit)
        XCTAssertEqual(c.state.hardware.confirmedLimit, 60)
        XCTAssertEqual(mock.setLimitCalls, [60, 100, 60])
        XCTAssertEqual(c.state.settings.defaultLimit, 60, "Default limit preserved")
        XCTAssertNil(SettingsStore(storage: storage).load().boostActiveSince)
        XCTAssertEqual(events, [.boostCompleted])

        // Duplicate full readings must not complete Boost again.
        mock.simulate(BatteryStatus(percentage: 100, isPluggedIn: true, isCharging: false, isFullyCharged: true))
        mock.simulate(BatteryStatus(percentage: 100, isPluggedIn: true, isCharging: false, isFullyCharged: true))
        await c.waitForIdle()
        XCTAssertEqual(events, [.boostCompleted])
        XCTAssertEqual(mock.setLimitCalls, [60, 100, 60])
    }

    func testBoostRestoresActiveScheduleRatherThanDefault() async {
        let rule = ScheduleRule(weekdays: [.monday], start: TimeOfDay(hour: 8, minute: 0), end: TimeOfDay(hour: 18, minute: 0), targetLimit: 90)
        let (c, mock, _, _) = await started(makeCoordinator(settings: UserSettings(defaultLimit: 60, rules: [rule])))
        XCTAssertEqual(c.state.hardware.confirmedLimit, 90)
        c.startBoost()
        await c.waitForIdle()
        mock.simulate(BatteryStatus(percentage: 100, isPluggedIn: true, isCharging: false))
        await c.waitForIdle()
        XCTAssertEqual(c.state.hardware.confirmedLimit, 90)
        XCTAssertEqual(c.state.settings.rules, [rule], "Schedule preserved")
    }

    func testBoostNotStartedWhenFull() async {
        let mock = MockBatteryController(status: BatteryStatus(percentage: 100, isPluggedIn: true, isCharging: false))
        let (c, _, _, _) = await started(makeCoordinator(mock: mock))
        XCTAssertEqual(c.startBoost(), .rejected(.alreadyFull))
        XCTAssertEqual(c.state.boost, .inactive)
    }

    func testBoostCancellation() async {
        let (c, mock, _, storage) = await started(makeCoordinator(settings: UserSettings(defaultLimit: 60)))
        c.startBoost()
        await c.waitForIdle()
        c.cancelBoost()
        await c.waitForIdle()
        XCTAssertEqual(c.state.boost, .inactive)
        XCTAssertEqual(c.state.hardware.confirmedLimit, 60)
        XCTAssertEqual(mock.setLimitCalls, [60, 100, 60])
        XCTAssertNil(SettingsStore(storage: storage).load().boostActiveSince)
    }

    func testDoubleBoostRejected() async {
        let (c, _, _, _) = await started(makeCoordinator())
        XCTAssertEqual(c.startBoost(), .started)
        XCTAssertEqual(c.startBoost(), .rejected(.alreadyEngaged))
    }

    func testBoostPersistsAcrossRestart() async {
        let storage = InMemoryStorage()
        let clock = ManualClock(now: monday)
        do {
            let (c, _, _, _) = await started(makeCoordinator(storage: storage, settings: UserSettings(defaultLimit: 60), clock: clock))
            c.startBoost()
            await c.waitForIdle()
            XCTAssertTrue(c.state.boost.isActive)
        }
        // Simulated app restart with a fresh controller.
        let (c2, mock2, _, _) = await started(makeCoordinator(storage: storage, clock: clock))
        XCTAssertTrue(c2.state.boost.isActive)
        XCTAssertEqual(c2.state.boost, .active(since: monday))
        XCTAssertEqual(mock2.setLimitCalls, [100])
    }

    func testRestoredBoostClearedIfHardwareFails() async {
        let storage = InMemoryStorage()
        let mock = MockBatteryController()
        mock.failingWrites = 1
        let (c, _, _, _) = await started(makeCoordinator(storage: storage, settings: UserSettings(defaultLimit: 60, boostActiveSince: monday), mock: mock))
        XCTAssertEqual(c.state.boost, .inactive)
        XCTAssertNil(SettingsStore(storage: storage).load().boostActiveSince)
    }

    func testFailedBoostWriteNeverClaimsActive() async {
        let (c, mock, _, storage) = await started(makeCoordinator(settings: UserSettings(defaultLimit: 60)))
        var events: [CoordinatorEvent] = []
        c.onEvent = { events.append($0) }
        mock.failingWrites = 1
        c.startBoost()
        await c.waitForIdle()
        XCTAssertEqual(c.state.boost, .inactive)
        XCTAssertNil(SettingsStore(storage: storage).load().boostActiveSince)
        XCTAssertEqual(events, [.boostFailed(.writeFailed(code: -1))])
        if case .failed = c.state.hardware {} else { XCTFail("Hardware failure must be visible") }
    }

    func testBoostSurvivesACDisconnectAndReconnect() async {
        let (c, mock, _, _) = await started(makeCoordinator(settings: UserSettings(defaultLimit: 60)))
        c.startBoost()
        await c.waitForIdle()
        mock.simulate(BatteryStatus(percentage: 70, isPluggedIn: false, isCharging: false))
        mock.simulate(BatteryStatus(percentage: 69, isPluggedIn: true, isCharging: true))
        await c.waitForIdle()
        XCTAssertTrue(c.state.boost.isActive)
        XCTAssertEqual(mock.setLimitCalls, [60, 100], "No writes on AC changes")
    }

    // MARK: Schedules

    func testScheduledTransitionFiresAndExpires() async {
        let rule = ScheduleRule(weekdays: [.monday], start: TimeOfDay(hour: 10, minute: 0), end: TimeOfDay(hour: 11, minute: 0), targetLimit: 100)
        let (c, mock, clock, _) = await started(makeCoordinator(settings: UserSettings(defaultLimit: 60, rules: [rule])))
        XCTAssertEqual(clock.pendingTimerDates, [TestTime.date(2026, 12, 14, 10)], "Exactly one timer, no polling")
        XCTAssertEqual(c.state.nextOccurrence?.rule.id, rule.id)

        clock.advance(to: TestTime.date(2026, 12, 14, 10))
        await c.waitForIdle()
        XCTAssertEqual(c.state.policy.source, .schedule(rule))
        XCTAssertEqual(c.state.hardware.confirmedLimit, 100)

        clock.advance(to: TestTime.date(2026, 12, 14, 11))
        await c.waitForIdle()
        XCTAssertEqual(c.state.policy.source, .defaultLimit)
        XCTAssertEqual(mock.setLimitCalls, [60, 100, 60])
        XCTAssertEqual(clock.pendingTimerDates, [TestTime.date(2026, 12, 21, 10)])
    }

    func testOverlappingRuleRejected() async {
        let (c, _, _, _) = await started(makeCoordinator())
        XCTAssertEqual(c.saveRule(.saturdayMorning()), .saved)
        let overlapping = ScheduleRule(weekdays: [.saturday], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 12, minute: 0), targetLimit: 90)
        guard case .rejected(let issues) = c.saveRule(overlapping) else { return XCTFail() }
        XCTAssertEqual(issues.count, 1)
        XCTAssertEqual(c.state.settings.rules.count, 1)
    }

    func testEditAndDeleteRule() async {
        let (c, _, _, storage) = await started(makeCoordinator())
        var rule = ScheduleRule.saturdayMorning()
        c.saveRule(rule)
        rule.targetLimit = 95
        XCTAssertEqual(c.saveRule(rule), .saved)
        XCTAssertEqual(c.state.settings.rules.first?.targetLimit, 95)
        c.deleteRule(id: rule.id)
        XCTAssertTrue(c.state.settings.rules.isEmpty)
        XCTAssertTrue(SettingsStore(storage: storage).load().rules.isEmpty)
    }

    func testWakeAfterScheduledTransitionAppliesCurrentPolicy() async {
        let rule = ScheduleRule(weekdays: [.monday], start: TimeOfDay(hour: 10, minute: 0), end: TimeOfDay(hour: 11, minute: 0), targetLimit: 100)
        let (c, mock, clock, _) = await started(makeCoordinator(settings: UserSettings(defaultLimit: 60, rules: [rule])))
        await c.prepareForSleep()
        XCTAssertEqual(mock.sleepPreparations, 1)
        // Mac sleeps through the whole rule; the timer never fires.
        clock.jump(to: TestTime.date(2026, 12, 14, 12))
        await c.systemDidWake()
        await c.waitForIdle()
        XCTAssertEqual(c.state.policy.source, .defaultLimit)
        XCTAssertEqual(c.state.hardware.confirmedLimit, 60)
        XCTAssertEqual(clock.pendingTimerDates, [TestTime.date(2026, 12, 21, 10)])

        // Wakes in the middle of a rule.
        clock.jump(to: TestTime.date(2026, 12, 21, 10, 30))
        await c.systemDidWake()
        await c.waitForIdle()
        XCTAssertEqual(c.state.hardware.confirmedLimit, 100)
    }

    func testTimeZoneChangeReevaluates() async {
        var calendar = TestTime.calendar("Asia/Seoul")
        let rule = ScheduleRule(weekdays: [.monday], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 10, minute: 0), targetLimit: 100)
        let clock = ManualClock(now: TestTime.date(2026, 12, 14, 9, 30, tz: "Asia/Seoul"))
        let store = SettingsStore(storage: InMemoryStorage())
        store.save(UserSettings(defaultLimit: 60, rules: [rule]))
        let mock = MockBatteryController(clock: clock)
        let c = ChargingCoordinator(hardware: mock, store: store, clock: clock, scheduler: clock, calendar: { calendar })
        await c.start()
        await c.waitForIdle()
        XCTAssertEqual(c.state.hardware.confirmedLimit, 100)

        // Travel to Tokyo? Same offset. Travel to London: it is 00:30 there.
        calendar = TestTime.calendar("Europe/London")
        c.significantTimeChange()
        await c.waitForIdle()
        XCTAssertEqual(c.state.policy.source, .defaultLimit)
        XCTAssertEqual(c.state.hardware.confirmedLimit, 60)
    }

    // MARK: Hardware support

    func testUnsupportedHardwareIsReadOnly() async {
        let mock = MockBatteryController(capabilities: .readOnly(.unsupportedFirmware))
        let (c, _, _, _) = await started(makeCoordinator(mock: mock))
        XCTAssertEqual(c.state.hardware, .readOnly(.unsupportedFirmware))
        XCTAssertNil(c.state.targetLimit)
        XCTAssertEqual(c.startBoost(), .rejected(.controlUnavailable))
        XCTAssertTrue(mock.setLimitCalls.isEmpty, "Read-only mode never writes")
        XCTAssertEqual(c.state.policy.requestedLimit, 80, "Requested limit still shown")
    }

    func testFailedWriteIsReportedAndNotRetriedOnEveryBatteryChange() async {
        let mock = MockBatteryController()
        mock.failingWrites = 100
        let (c, _, _, _) = await started(makeCoordinator(mock: mock))
        XCTAssertEqual(c.state.hardware, .failed(limit: 80, error: .writeFailed(code: -1)))
        for p in 61...65 { mock.simulate(BatteryStatus(percentage: p, isPluggedIn: true, isCharging: true)) }
        await c.waitForIdle()
        await drainTasks()
        XCTAssertEqual(mock.setLimitCalls, [80], "No write storm after failure")

        mock.failingWrites = 0
        c.retryHardware()
        await c.waitForIdle()
        XCTAssertEqual(c.state.hardware.confirmedLimit, 80)
    }

    func testVerificationMismatchIsFailure() async {
        let mock = MockBatteryController()
        mock.verificationSucceeds = false
        let (c, _, _, _) = await started(makeCoordinator(mock: mock))
        XCTAssertEqual(c.state.hardware, .failed(limit: 80, error: .verificationFailed))
    }

    func testEnforcementFailureSurfaces() async {
        let (c, mock, _, _) = await started(makeCoordinator())
        mock.simulateEnforcementFailure(.writeFailed(code: 3))
        XCTAssertEqual(c.state.hardware, .failed(limit: 80, error: .writeFailed(code: 3)))
    }

    func testUnsupportedLimitSnapsToNearestSupported() async {
        let caps = HardwareCapabilities(mode: .readWrite, supportedLimits: [80, 85, 90, 95, 100], backendIdentifier: "native", isSimulated: true)
        let mock = MockBatteryController(capabilities: caps)
        let (c, _, _, _) = await started(makeCoordinator(settings: UserSettings(defaultLimit: 60), mock: mock))
        XCTAssertEqual(c.state.policy.requestedLimit, 60)
        XCTAssertEqual(c.state.targetLimit, 80)
        XCTAssertEqual(c.state.hardware.confirmedLimit, 80)
    }

    func testShutdownRestoresSystemDefaults() async {
        let (c, mock, _, _) = await started(makeCoordinator())
        await c.shutdown()
        XCTAssertEqual(mock.restoreCalls, 1)
    }

    func testPreferencesDoNotTouchPolicyFields() async {
        let (c, mock, _, _) = await started(makeCoordinator())
        c.updatePreferences { $0.language = .korean; $0.defaultLimit = 50 }
        await c.waitForIdle()
        XCTAssertEqual(c.state.settings.language, .korean)
        XCTAssertEqual(c.state.settings.defaultLimit, 80)
        XCTAssertEqual(mock.setLimitCalls, [80])
    }
}
