// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

/// Boost lifecycle.
///
/// `starting` means the user asked for Boost but the hardware has not yet
/// confirmed charging up to 100%. The UI must not present Boost as active
/// in this phase.
public enum BoostPhase: Equatable, Sendable {
    case inactive
    case starting(requestedAt: Date)
    case active(since: Date)

    /// Whether Boost participates in policy resolution.
    public var isEngaged: Bool { self != .inactive }

    public var isActive: Bool {
        if case .active = self { return true }
        return false
    }
}

public enum BoostRejection: Error, Equatable, Sendable {
    case alreadyFull
    case alreadyEngaged
    case controlUnavailable
    case batteryUnavailable
}

public enum BoostStartResult: Equatable, Sendable {
    case started
    case rejected(BoostRejection)
}

public enum BoostEvent: Equatable, Sendable {
    case completed
}

/// Deterministic Boost state machine. Contains no I/O.
public struct BoostStateMachine: Equatable, Sendable {
    public private(set) var phase: BoostPhase = .inactive

    public init() {}

    /// Restores a persisted Boost. It re-enters `starting` so that hardware
    /// state is confirmed again before Boost is shown as active.
    public mutating func restore(activeSince: Date?) {
        phase = activeSince.map { .starting(requestedAt: $0) } ?? .inactive
    }

    /// The value that should be persisted. Only confirmed Boosts are persisted.
    public var persistedActiveSince: Date? {
        if case let .active(since) = phase { return since }
        return nil
    }

    public mutating func requestStart(battery: BatteryStatus?, canControl: Bool, now: Date) -> BoostStartResult {
        guard phase == .inactive else { return .rejected(.alreadyEngaged) }
        guard canControl else { return .rejected(.controlUnavailable) }
        guard let battery else { return .rejected(.batteryUnavailable) }
        guard !battery.isFull else { return .rejected(.alreadyFull) }
        phase = .starting(requestedAt: now)
        return .started
    }

    /// Called once the hardware has confirmed the 100% limit.
    @discardableResult
    public mutating func confirmStarted() -> Bool {
        guard case let .starting(requestedAt) = phase else { return false }
        phase = .active(since: requestedAt)
        return true
    }

    /// Called when the hardware could not apply the 100% limit.
    @discardableResult
    public mutating func startFailed() -> Bool {
        guard case .starting = phase else { return false }
        phase = .inactive
        return true
    }

    @discardableResult
    public mutating func cancel() -> Bool {
        guard phase != .inactive else { return false }
        phase = .inactive
        return true
    }

    /// Evaluates a new battery reading. Completion is idempotent: it is
    /// reported exactly once, on the transition from `active` to `inactive`.
    public mutating func evaluate(battery: BatteryStatus) -> BoostEvent? {
        guard case .active = phase, battery.isFull else { return nil }
        phase = .inactive
        return .completed
    }
}
