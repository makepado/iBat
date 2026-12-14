// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

/// A snapshot of the battery as reported by the operating system.
///
/// This is *observed* state only. It never contains user intent.
public struct BatteryStatus: Equatable, Sendable {
    /// State of charge, 0...100.
    public var percentage: Int
    /// Whether external (AC / USB-C) power is connected.
    public var isPluggedIn: Bool
    /// Whether the battery is currently being charged.
    public var isCharging: Bool
    /// Whether the OS considers the battery fully charged.
    public var isFullyCharged: Bool

    public init(percentage: Int, isPluggedIn: Bool, isCharging: Bool, isFullyCharged: Bool = false) {
        self.percentage = min(max(percentage, 0), 100)
        self.isPluggedIn = isPluggedIn
        self.isCharging = isCharging
        self.isFullyCharged = isFullyCharged
    }

    /// True when the battery should be considered full for Boost purposes.
    public var isFull: Bool { percentage >= 100 || isFullyCharged }
}

/// Why a device cannot be controlled. Values are stable identifiers; the
/// user-facing explanation is localized by the app.
public enum UnsupportedReason: String, Codable, Sendable, Equatable {
    /// No internal battery was found (e.g. desktop Mac).
    case noBattery
    /// Intel Macs are not supported by the hardware adapter.
    case notAppleSilicon
    /// The SMC does not expose a verified charge-control interface.
    case unsupportedFirmware
    /// Charge-control keys exist but the firmware refuses writes.
    case controlRejected
    /// The user has not enabled hardware charge control in Settings.
    case controlDisabled
    /// The privileged helper is not installed or not approved.
    case helperUnavailable
    /// The helper needs approval in System Settings › Login Items.
    case helperRequiresApproval
    /// The app is not signed with a Developer ID / team identity, so the
    /// helper refuses to talk to it.
    case unsignedBuild
}

/// How the current device can be controlled.
public enum ControlMode: Equatable, Sendable {
    /// Hardware writes are possible and verified by read-back.
    case readWrite
    /// Only battery status can be read.
    case readOnly(UnsupportedReason)

    public var canControl: Bool {
        if case .readWrite = self { return true }
        return false
    }
}

/// Capabilities reported by a `BatteryHardwareController`.
public struct HardwareCapabilities: Equatable, Sendable {
    public var mode: ControlMode
    /// Charge limits the adapter can enforce, ascending. Empty in read-only mode.
    public var supportedLimits: [Int]
    /// Stable, non-localized identifier of the active backend (for diagnostics).
    public var backendIdentifier: String
    /// True when the controller is a simulation and does not touch hardware.
    public var isSimulated: Bool

    public init(mode: ControlMode, supportedLimits: [Int], backendIdentifier: String, isSimulated: Bool = false) {
        self.mode = mode
        self.supportedLimits = mode.canControl ? supportedLimits.sorted() : []
        self.backendIdentifier = backendIdentifier
        self.isSimulated = isSimulated
    }

    public static func readOnly(_ reason: UnsupportedReason, backend: String = "none", simulated: Bool = false) -> HardwareCapabilities {
        HardwareCapabilities(mode: .readOnly(reason), supportedLimits: [], backendIdentifier: backend, isSimulated: simulated)
    }

    /// Standard range offered by gate-based adapters: 50...100 in 5% steps.
    public static let standardLimits: [Int] = Array(stride(from: 50, through: 100, by: 5))

    /// Maps a requested limit to the nearest limit the hardware supports.
    /// Ties resolve upwards (towards more charge) so that the user is never
    /// surprised by less charge than requested. Returns nil in read-only mode.
    public func nearestSupportedLimit(to requested: Int) -> Int? {
        guard mode.canControl, !supportedLimits.isEmpty else { return nil }
        return supportedLimits.min { a, b in
            let da = abs(a - requested), db = abs(b - requested)
            return da == db ? a > b : da < db
        }
    }
}

/// Errors produced by hardware adapters. Associated values are diagnostic only.
public enum HardwareError: Error, Equatable, Sendable {
    case unsupported(UnsupportedReason)
    case batteryUnavailable
    case helperUnavailable
    case writeFailed(code: Int32)
    case readFailed(code: Int32)
    /// The hardware did not report the state we wrote.
    case verificationFailed
    case invalidLimit(Int)
    case timeout
}

/// The limit configuration that the hardware layer has confirmed.
public struct AppliedLimit: Equatable, Sendable {
    public var limit: Int
    public var confirmedAt: Date

    public init(limit: Int, confirmedAt: Date) {
        self.limit = limit
        self.confirmedAt = confirmedAt
    }
}
