// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import XCTest
@testable import iBatteryCore

final class ChargeGatePolicyTests: XCTestCase {
    func testDecisions() {
        XCTAssertEqual(ChargeGatePolicy.desiredState(limit: 100, percentage: 100, current: .inhibited), .allowed)
        XCTAssertEqual(ChargeGatePolicy.desiredState(limit: 60, percentage: 60, current: .allowed), .inhibited)
        XCTAssertEqual(ChargeGatePolicy.desiredState(limit: 60, percentage: 95, current: nil), .inhibited, "Above limit: stop charging, never discharge")
        XCTAssertEqual(ChargeGatePolicy.desiredState(limit: 60, percentage: 57, current: .inhibited), .allowed)
        XCTAssertEqual(ChargeGatePolicy.desiredState(limit: 60, percentage: 58, current: .inhibited), .inhibited, "Hysteresis band keeps state")
        XCTAssertEqual(ChargeGatePolicy.desiredState(limit: 60, percentage: 58, current: .allowed), .allowed)
        XCTAssertEqual(ChargeGatePolicy.desiredState(limit: 60, percentage: 59, current: nil), .allowed)
    }

    func testConsistency() {
        XCTAssertTrue(ChargeGatePolicy.isConsistent(.inhibited, limit: 80, percentage: 80))
        XCTAssertFalse(ChargeGatePolicy.isConsistent(.allowed, limit: 80, percentage: 81))
        XCTAssertTrue(ChargeGatePolicy.isConsistent(.allowed, limit: 80, percentage: 78))
        XCTAssertTrue(ChargeGatePolicy.isConsistent(.inhibited, limit: 80, percentage: 78))
        XCTAssertFalse(ChargeGatePolicy.isConsistent(.inhibited, limit: 100, percentage: 50))
    }
}

@MainActor
final class GateEnforcingBatteryControllerTests: XCTestCase {
    private func make(percentage: Int = 50) -> (GateEnforcingBatteryController, FakeGate, FakeBatterySource) {
        let gate = FakeGate()
        let source = FakeBatterySource(BatteryStatus(percentage: percentage, isPluggedIn: true, isCharging: true))
        let controller = GateEnforcingBatteryController(gate: gate, source: source, clock: ManualClock(now: Date()))
        return (controller, gate, source)
    }

    func testCapabilities() async {
        let (c, gate, source) = make()
        let caps = await c.readHardwareCapabilities()
        XCTAssertEqual(caps.mode, .readWrite)
        XCTAssertEqual(caps.supportedLimits, HardwareCapabilities.standardLimits)

        gate.availability = .unavailable(.unsupportedFirmware)
        let ro = await c.readHardwareCapabilities()
        XCTAssertEqual(ro.mode, .readOnly(.unsupportedFirmware))

        source.status = nil
        let none = await c.readHardwareCapabilities()
        XCTAssertEqual(none.mode, .readOnly(.noBattery))
    }

    func testEnforcesLimitWithMinimalWrites() async throws {
        let (c, gate, source) = make(percentage: 55)
        _ = await c.readHardwareCapabilities()
        var events: [HardwareEvent] = []
        let obs = c.observeBatteryChanges { events.append($0) }
        defer { obs.cancel() }

        _ = try await c.setChargeLimit(60)
        let afterSet = try await c.verifyAppliedChargeLimit(60)
        XCTAssertTrue(afterSet)
        XCTAssertEqual(gate.writes, [.allowed])

        for p in 56...59 { source.push(p); await drainTasks() }
        XCTAssertEqual(gate.writes, [.allowed], "No writes while below limit")

        source.push(60); await drainTasks()
        XCTAssertEqual(gate.writes, [.allowed, .inhibited])
        XCTAssertEqual(gate.state, .inhibited)

        source.push(59); await drainTasks()
        source.push(58); await drainTasks()
        XCTAssertEqual(gate.writes.count, 2, "Hysteresis prevents toggling")
        source.push(57); await drainTasks()
        XCTAssertEqual(gate.writes, [.allowed, .inhibited, .allowed])
        XCTAssertEqual(events.count, 8)
    }

    func testVerificationFailureThrows() async {
        let (c, gate, _) = make(percentage: 70)
        _ = await c.readHardwareCapabilities()
        gate.state = .allowed
        gate.ignoreWrites = true
        do {
            _ = try await c.setChargeLimit(60)
            XCTFail("Expected verification failure")
        } catch {
            XCTAssertEqual(error as? HardwareError, .verificationFailed)
        }
    }

    func testWriteFailureDuringEnforcementIsReported() async throws {
        let (c, gate, source) = make(percentage: 50)
        _ = await c.readHardwareCapabilities()
        var failures: [HardwareError] = []
        let obs = c.observeBatteryChanges { if case let .enforcementFailed(e) = $0 { failures.append(e) } }
        defer { obs.cancel() }
        _ = try await c.setChargeLimit(60)
        gate.failWrites = true
        source.push(61); await drainTasks()
        XCTAssertEqual(failures, [.writeFailed(code: 5)])
    }

    func testReadOnlyRejectsWrites() async {
        let (c, gate, _) = make()
        gate.availability = .unavailable(.helperUnavailable)
        _ = await c.readHardwareCapabilities()
        do {
            _ = try await c.setChargeLimit(80)
            XCTFail()
        } catch {
            XCTAssertEqual(error as? HardwareError, .unsupported(.helperUnavailable))
        }
        XCTAssertTrue(gate.writes.isEmpty)
    }

    func testSleepPausesChargingAndWakeReverifies() async throws {
        let (c, gate, source) = make(percentage: 40)
        _ = await c.readHardwareCapabilities()
        _ = try await c.setChargeLimit(80)
        XCTAssertEqual(gate.state, .allowed)
        await c.prepareForSleep()
        XCTAssertEqual(gate.state, .inhibited, "No overshoot possible while asleep")
        source.push(41); await drainTasks()
        XCTAssertEqual(gate.state, .inhibited, "No enforcement while sleeping")
        await c.systemDidWake()
        _ = try await c.setChargeLimit(80)
        XCTAssertEqual(gate.state, .allowed)
    }

    func testSleepWithFullLimitKeepsCharging() async throws {
        let (c, gate, _) = make(percentage: 40)
        _ = await c.readHardwareCapabilities()
        _ = try await c.setChargeLimit(100)
        await c.prepareForSleep()
        XCTAssertEqual(gate.state, .allowed)
    }

    func testRestoreSystemDefaultsAllowsCharging() async throws {
        let (c, gate, _) = make(percentage: 90)
        _ = await c.readHardwareCapabilities()
        _ = try await c.setChargeLimit(80)
        XCTAssertEqual(gate.state, .inhibited)
        await c.restoreSystemDefaults()
        XCTAssertEqual(gate.state, .allowed)
        let limit = try await c.readCurrentChargeLimit()
        XCTAssertNil(limit)
    }

    func testInvalidLimitRejected() async {
        let (c, _, _) = make()
        _ = await c.readHardwareCapabilities()
        do { _ = try await c.setChargeLimit(30); XCTFail() } catch {
            XCTAssertEqual(error as? HardwareError, .invalidLimit(30))
        }
    }
}
