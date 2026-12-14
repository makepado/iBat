// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

/// Events emitted by a hardware controller.
public enum HardwareEvent: Equatable, Sendable {
    case batteryChanged(BatteryStatus)
    /// The controller failed to keep the confirmed limit enforced on its own
    /// (e.g. a charge gate write failed while the battery crossed the limit).
    case enforcementFailed(HardwareError)
}

/// Keeps a hardware observation alive; cancels it on `cancel()` or deinit.
public final class HardwareObservation {
    private var onCancel: (() -> Void)?
    public init(onCancel: @escaping () -> Void) { self.onCancel = onCancel }
    public func cancel() { onCancel?(); onCancel = nil }
    deinit { cancel() }
}

/// Abstraction over battery hardware. The charge policy engine only talks to
/// this protocol, which keeps it independent of how (or whether) a limit can
/// be enforced on the current Mac.
@MainActor
public protocol BatteryHardwareController: AnyObject {
    func readBatteryStatus() async throws -> BatteryStatus
    func readHardwareCapabilities() async -> HardwareCapabilities
    /// The limit the controller is currently enforcing, or nil if none.
    func readCurrentChargeLimit() async throws -> Int?
    /// Applies `limit`. Must only return successfully if the hardware state
    /// was written *and read back* as expected.
    func setChargeLimit(_ limit: Int) async throws -> AppliedLimit
    /// Re-reads hardware state and checks it is consistent with `limit`.
    func verifyAppliedChargeLimit(_ limit: Int) async throws -> Bool
    func observeBatteryChanges(_ handler: @escaping @MainActor (HardwareEvent) -> Void) -> HardwareObservation
    /// Called before system sleep. Implementations should move to a state that
    /// cannot overshoot the current limit while the app is suspended.
    func prepareForSleep() async
    /// Called after wake, before the coordinator reconciles.
    func systemDidWake() async
    /// Returns hardware to macOS default behaviour (charging allowed).
    /// Called when the user disables control or quits the app.
    func restoreSystemDefaults() async
}
