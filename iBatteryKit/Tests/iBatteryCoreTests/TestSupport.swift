// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
@testable import iBatteryCore

enum TestTime {
    static func calendar(_ tz: String = "Asia/Seoul", firstWeekday: Int = 1) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: tz)!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, tz: String = "Asia/Seoul") -> Date {
        var c = DateComponents()
        c.year = y; c.month = m; c.day = d; c.hour = h; c.minute = min
        return calendar(tz).date(from: c)!
    }
}

extension ScheduleRule {
    /// Sample: Saturday 07:00–11:00 → 100%.
    static func saturdayMorning(limit: Int = 100) -> ScheduleRule {
        ScheduleRule(weekdays: [.saturday], start: TimeOfDay(hour: 7, minute: 0), end: TimeOfDay(hour: 11, minute: 0), targetLimit: limit)
    }

    /// Sample: Sunday 08:00–10:00 → 90%.
    static func sundayMorning(limit: Int = 90) -> ScheduleRule {
        ScheduleRule(weekdays: [.sunday], start: TimeOfDay(hour: 8, minute: 0), end: TimeOfDay(hour: 10, minute: 0), targetLimit: limit)
    }
}

/// Fake gate for exercising `GateEnforcingBatteryController` without hardware.
@MainActor
final class FakeGate: ChargeGate {
    var availability: ChargeGateAvailability = .available(backendIdentifier: "fake")
    var state: ChargeGateState = .allowed
    var writes: [ChargeGateState] = []
    var failWrites = false
    /// Simulates firmware that ignores writes (read-back mismatch).
    var ignoreWrites = false

    func probe() async -> ChargeGateAvailability { availability }
    func read() async throws -> ChargeGateState { state }
    func write(_ newState: ChargeGateState) async throws {
        writes.append(newState)
        if failWrites { throw HardwareError.writeFailed(code: 5) }
        if !ignoreWrites { state = newState }
    }
}

@MainActor
final class FakeBatterySource: BatteryStatusSource {
    var status: BatteryStatus?
    private var handler: (@MainActor (BatteryStatus) -> Void)?

    init(_ status: BatteryStatus?) { self.status = status }

    func currentStatus() throws -> BatteryStatus {
        guard let status else { throw HardwareError.batteryUnavailable }
        return status
    }

    func startObserving(_ handler: @escaping @MainActor (BatteryStatus) -> Void) -> HardwareObservation {
        self.handler = handler
        return HardwareObservation {}
    }

    func push(_ percentage: Int, pluggedIn: Bool = true) {
        let s = BatteryStatus(percentage: percentage, isPluggedIn: pluggedIn, isCharging: false)
        status = s
        handler?(s)
    }
}

/// Lets queued main-actor tasks run.
@MainActor
func drainTasks() async {
    for _ in 0..<20 { await Task.yield() }
}
