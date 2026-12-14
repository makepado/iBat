// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

/// Binary charging gate exposed by Apple Silicon SMC firmware.
///
/// On Apple Silicon there is no firmware register that means "stop at N%"
/// (outside Apple's own 80–100% feature). A limit is maintained by
/// inhibiting charging when the battery reaches the limit and allowing it
/// again once it has dropped below the limit by a small hysteresis.
public enum ChargeGateState: Equatable, Sendable {
    case allowed
    case inhibited
}

public enum ChargeGateAvailability: Equatable, Sendable {
    case available(backendIdentifier: String)
    case unavailable(UnsupportedReason)
}

/// Low-level gate access (implemented over XPC by the privileged helper).
@MainActor
public protocol ChargeGate: AnyObject {
    func probe() async -> ChargeGateAvailability
    func read() async throws -> ChargeGateState
    func write(_ state: ChargeGateState) async throws
}

/// Source of battery readings (IOKit power sources on macOS).
@MainActor
public protocol BatteryStatusSource: AnyObject {
    func currentStatus() throws -> BatteryStatus
    func startObserving(_ handler: @escaping @MainActor (BatteryStatus) -> Void) -> HardwareObservation
}

/// Pure decision function for gate-based limit enforcement.
public enum ChargeGatePolicy {
    public static let defaultHysteresis = 3

    /// - Limit 100% always allows charging (macOS default behaviour).
    /// - At or above the limit, charging is inhibited. The battery is never
    ///   actively discharged; it simply stops charging.
    /// - At or below `limit - hysteresis`, charging is allowed.
    /// - In between, the current state is kept to avoid rapid toggling. With
    ///   an unknown current state, charging is allowed so the limit is reached.
    public static func desiredState(limit: Int, percentage: Int, current: ChargeGateState?, hysteresis: Int = defaultHysteresis) -> ChargeGateState {
        if limit >= 100 { return .allowed }
        if percentage >= limit { return .inhibited }
        if percentage <= limit - hysteresis { return .allowed }
        return current ?? .allowed
    }

    /// Whether `state` is an acceptable gate state for `limit` at `percentage`.
    public static func isConsistent(_ state: ChargeGateState, limit: Int, percentage: Int, hysteresis: Int = defaultHysteresis) -> Bool {
        if limit >= 100 { return state == .allowed }
        if percentage >= limit { return state == .inhibited }
        if percentage <= limit - hysteresis { return state == .allowed }
        return true
    }
}

/// A `BatteryHardwareController` that enforces limits by toggling a
/// `ChargeGate` as battery readings arrive. Writes happen only when the
/// desired gate state changes, and every write is verified by read-back.
@MainActor
public final class GateEnforcingBatteryController: BatteryHardwareController {
    private let gate: ChargeGate
    private let source: BatteryStatusSource
    private let clock: DateProviding
    private let hysteresis: Int

    public private(set) var enforcedLimit: Int?
    public private(set) var verifiedGateState: ChargeGateState?
    public private(set) var gateWriteCount = 0
    private var lastStatus: BatteryStatus?
    private var isSleeping = false
    private var capabilities: HardwareCapabilities?
    private var handlers: [UUID: @MainActor (HardwareEvent) -> Void] = [:]
    private var sourceObservation: HardwareObservation?
    private var enforcing = false
    private var enforcePending = false

    public init(gate: ChargeGate, source: BatteryStatusSource, clock: DateProviding, hysteresis: Int = ChargeGatePolicy.defaultHysteresis) {
        self.gate = gate
        self.source = source
        self.clock = clock
        self.hysteresis = hysteresis
    }

    public func readBatteryStatus() async throws -> BatteryStatus {
        let status = try source.currentStatus()
        lastStatus = status
        return status
    }

    public func readHardwareCapabilities() async -> HardwareCapabilities {
        if (try? source.currentStatus()) == nil {
            let caps = HardwareCapabilities.readOnly(.noBattery)
            capabilities = caps
            return caps
        }
        let caps: HardwareCapabilities
        switch await gate.probe() {
        case let .available(backend):
            caps = HardwareCapabilities(mode: .readWrite, supportedLimits: HardwareCapabilities.standardLimits, backendIdentifier: backend)
        case let .unavailable(reason):
            caps = .readOnly(reason)
        }
        capabilities = caps
        return caps
    }

    public func readCurrentChargeLimit() async throws -> Int? {
        guard enforcedLimit != nil else { return nil }
        verifiedGateState = try await gate.read()
        return enforcedLimit
    }

    public func setChargeLimit(_ limit: Int) async throws -> AppliedLimit {
        guard UserSettings.limitRange.contains(limit) else { throw HardwareError.invalidLimit(limit) }
        if let capabilities, case let .readOnly(reason) = capabilities.mode { throw HardwareError.unsupported(reason) }
        let status = try lastStatus ?? source.currentStatus()
        lastStatus = status
        // Always verify on an explicit request (reconciliation), even if we
        // believe the gate is already in the right state.
        let desired = ChargeGatePolicy.desiredState(limit: limit, percentage: status.percentage, current: verifiedGateState, hysteresis: hysteresis)
        try await writeVerified(desired)
        enforcedLimit = limit
        return AppliedLimit(limit: limit, confirmedAt: clock.now)
    }

    public func verifyAppliedChargeLimit(_ limit: Int) async throws -> Bool {
        guard enforcedLimit == limit else { return false }
        let state = try await gate.read()
        verifiedGateState = state
        let percentage = try (lastStatus ?? source.currentStatus()).percentage
        return ChargeGatePolicy.isConsistent(state, limit: limit, percentage: percentage, hysteresis: hysteresis)
    }

    public func observeBatteryChanges(_ handler: @escaping @MainActor (HardwareEvent) -> Void) -> HardwareObservation {
        let id = UUID()
        handlers[id] = handler
        if sourceObservation == nil {
            sourceObservation = source.startObserving { [weak self] status in
                self?.batteryDidChange(status)
            }
        }
        return HardwareObservation { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.handlers[id] = nil
                if self.handlers.isEmpty { self.sourceObservation = nil }
            }
        }
    }

    public func prepareForSleep() async {
        isSleeping = true
        // With a limit below 100% the app cannot react while asleep, so
        // charging is paused to guarantee no overshoot.
        guard let limit = enforcedLimit, limit < 100, verifiedGateState != .inhibited else { return }
        do { try await writeVerified(.inhibited) } catch { emit(.enforcementFailed(error as? HardwareError ?? .verificationFailed)) }
    }

    public func systemDidWake() async {
        isSleeping = false
        verifiedGateState = nil // Unknown after sleep; next reconcile re-verifies.
    }

    public func restoreSystemDefaults() async {
        enforcedLimit = nil
        if verifiedGateState == .allowed { return }
        try? await writeVerified(.allowed)
    }

    // MARK: - Enforcement

    private func batteryDidChange(_ status: BatteryStatus) {
        lastStatus = status
        emit(.batteryChanged(status))
        guard enforcedLimit != nil, !isSleeping else { return }
        Task { await enforceSerially() }
    }

    private func enforceSerially() async {
        if enforcing { enforcePending = true; return }
        enforcing = true
        defer { enforcing = false }
        repeat {
            enforcePending = false
            guard let limit = enforcedLimit, let status = lastStatus, !isSleeping else { return }
            let desired = ChargeGatePolicy.desiredState(limit: limit, percentage: status.percentage, current: verifiedGateState, hysteresis: hysteresis)
            guard desired != verifiedGateState else { continue }
            do {
                try await writeVerified(desired)
            } catch {
                emit(.enforcementFailed(error as? HardwareError ?? .verificationFailed))
                return
            }
        } while enforcePending
    }

    private func writeVerified(_ state: ChargeGateState) async throws {
        verifiedGateState = nil
        gateWriteCount += 1
        try await gate.write(state)
        let readBack = try await gate.read()
        guard readBack == state else { throw HardwareError.verificationFailed }
        verifiedGateState = readBack
    }

    private func emit(_ event: HardwareEvent) {
        for handler in handlers.values { handler(event) }
    }
}
