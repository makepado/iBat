// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

/// A fully simulated controller. It never touches hardware and always
/// reports `isSimulated == true`, so the UI can label it clearly.
@MainActor
public final class MockBatteryController: BatteryHardwareController {
    public var status: BatteryStatus?
    public var capabilities: HardwareCapabilities
    public private(set) var appliedLimit: Int?
    public private(set) var setLimitCalls: [Int] = []
    public private(set) var sleepPreparations = 0
    public private(set) var restoreCalls = 0

    /// Number of upcoming `setChargeLimit` calls that should fail.
    public var failingWrites = 0
    public var writeError: HardwareError = .writeFailed(code: -1)
    /// When false, `verifyAppliedChargeLimit` reports a mismatch.
    public var verificationSucceeds = true
    public var statusReadFails = false

    private var handlers: [UUID: @MainActor (HardwareEvent) -> Void] = [:]
    private let clock: DateProviding

    public init(status: BatteryStatus? = BatteryStatus(percentage: 60, isPluggedIn: true, isCharging: false),
                capabilities: HardwareCapabilities = HardwareCapabilities(mode: .readWrite, supportedLimits: HardwareCapabilities.standardLimits, backendIdentifier: "mock", isSimulated: true),
                clock: DateProviding = SystemClock()) {
        self.status = status
        self.capabilities = capabilities
        self.clock = clock
    }

    public func readBatteryStatus() async throws -> BatteryStatus {
        guard !statusReadFails, let status else { throw HardwareError.batteryUnavailable }
        return status
    }

    public func readHardwareCapabilities() async -> HardwareCapabilities { capabilities }

    public func readCurrentChargeLimit() async throws -> Int? { appliedLimit }

    public func setChargeLimit(_ limit: Int) async throws -> AppliedLimit {
        setLimitCalls.append(limit)
        if case let .readOnly(reason) = capabilities.mode { throw HardwareError.unsupported(reason) }
        guard capabilities.supportedLimits.contains(limit) else { throw HardwareError.invalidLimit(limit) }
        if failingWrites > 0 {
            failingWrites -= 1
            throw writeError
        }
        appliedLimit = limit
        return AppliedLimit(limit: limit, confirmedAt: clock.now)
    }

    public func verifyAppliedChargeLimit(_ limit: Int) async throws -> Bool {
        verificationSucceeds && appliedLimit == limit
    }

    public func observeBatteryChanges(_ handler: @escaping @MainActor (HardwareEvent) -> Void) -> HardwareObservation {
        let id = UUID()
        handlers[id] = handler
        return HardwareObservation { [weak self] in
            MainActor.assumeIsolated { self?.handlers[id] = nil }
        }
    }

    public func prepareForSleep() async { sleepPreparations += 1 }
    public func systemDidWake() async {}
    public func restoreSystemDefaults() async {
        restoreCalls += 1
        appliedLimit = nil
    }

    // MARK: - Simulation helpers

    /// Pushes a new battery reading to observers.
    public func simulate(_ status: BatteryStatus) {
        self.status = status
        for handler in handlers.values { handler(.batteryChanged(status)) }
    }

    public func simulateEnforcementFailure(_ error: HardwareError) {
        for handler in handlers.values { handler(.enforcementFailed(error)) }
    }
}

/// Read-only controller for Macs (or configurations) where charge control is
/// not available. Battery status is still shown.
@MainActor
public final class UnsupportedBatteryController: BatteryHardwareController {
    private let source: BatteryStatusSource?
    private let reason: UnsupportedReason

    public init(reason: UnsupportedReason, source: BatteryStatusSource?) {
        self.reason = reason
        self.source = source
    }

    public func readBatteryStatus() async throws -> BatteryStatus {
        guard let source else { throw HardwareError.batteryUnavailable }
        return try source.currentStatus()
    }

    public func readHardwareCapabilities() async -> HardwareCapabilities {
        if let source, (try? source.currentStatus()) != nil { return .readOnly(reason) }
        return .readOnly(.noBattery)
    }

    public func readCurrentChargeLimit() async throws -> Int? { nil }
    public func setChargeLimit(_ limit: Int) async throws -> AppliedLimit { throw HardwareError.unsupported(reason) }
    public func verifyAppliedChargeLimit(_ limit: Int) async throws -> Bool { false }

    public func observeBatteryChanges(_ handler: @escaping @MainActor (HardwareEvent) -> Void) -> HardwareObservation {
        guard let source else { return HardwareObservation {} }
        let inner = source.startObserving { handler(.batteryChanged($0)) }
        return HardwareObservation { inner.cancel() }
    }

    public func prepareForSleep() async {}
    public func systemDidWake() async {}
    public func restoreSystemDefaults() async {}
}
