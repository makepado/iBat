// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import Security
import ServiceManagement
import iBatteryCore

/// Production `BatteryHardwareController` for MacBooks.
///
/// Validates architecture, user opt-in, code signature, helper installation
/// state, and SMC firmware capabilities before permitting any charge-limit write.
/// On unsupported devices or configurations, falls back cleanly to read-only mode.
@MainActor
public final class MacBatteryController: BatteryHardwareController {
    private let source: BatteryStatusSource
    private let gate: XPCHelperChargeGate
    private let gateController: GateEnforcingBatteryController
    private let isControlEnabled: () -> Bool

    public init(source: BatteryStatusSource? = nil,
                gate: XPCHelperChargeGate? = nil,
                clock: DateProviding = SystemClock(),
                isControlEnabled: @escaping () -> Bool) {
        let resolvedSource = source ?? IOKitBatteryStatusSource()
        let resolvedGate = gate ?? XPCHelperChargeGate()
        self.source = resolvedSource
        self.gate = resolvedGate
        self.gateController = GateEnforcingBatteryController(gate: resolvedGate, source: resolvedSource, clock: clock)
        self.isControlEnabled = isControlEnabled
    }

    public func readBatteryStatus() async throws -> BatteryStatus {
        try source.currentStatus()
    }

    public func readHardwareCapabilities() async -> HardwareCapabilities {
        guard (try? source.currentStatus()) != nil else {
            return .readOnly(.noBattery, backend: "iokit")
        }

        #if !arch(arm64)
        return .readOnly(.notAppleSilicon, backend: "iokit")
        #else
        guard isControlEnabled() else {
            return .readOnly(.controlDisabled, backend: "iokit")
        }

        guard Self.readOwnTeamIdentifier() != nil else {
            return .readOnly(.unsignedBuild, backend: "iokit")
        }

        let daemonStatus = SMAppService.daemon(plistName: HelperConstants.daemonPlistName).status
        switch daemonStatus {
        case .enabled:
            return await gateController.readHardwareCapabilities()
        case .requiresApproval:
            return .readOnly(.helperRequiresApproval, backend: "xpc")
        case .notRegistered, .notFound:
            return .readOnly(.helperUnavailable, backend: "xpc")
        @unknown default:
            return .readOnly(.helperUnavailable, backend: "xpc")
        }
        #endif
    }

    public func readCurrentChargeLimit() async throws -> Int? {
        try await gateController.readCurrentChargeLimit()
    }

    public func setChargeLimit(_ limit: Int) async throws -> AppliedLimit {
        let caps = await readHardwareCapabilities()
        if case let .readOnly(reason) = caps.mode {
            throw HardwareError.unsupported(reason)
        }
        return try await gateController.setChargeLimit(limit)
    }

    public func verifyAppliedChargeLimit(_ limit: Int) async throws -> Bool {
        try await gateController.verifyAppliedChargeLimit(limit)
    }

    public func observeBatteryChanges(_ handler: @escaping @MainActor (HardwareEvent) -> Void) -> HardwareObservation {
        gateController.observeBatteryChanges(handler)
    }

    public func prepareForSleep() async {
        await gateController.prepareForSleep()
    }

    public func systemDidWake() async {
        await gateController.systemDidWake()
    }

    public func restoreSystemDefaults() async {
        await gateController.restoreSystemDefaults()
        await gate.restoreDefaults()
    }

    public nonisolated static func readOwnTeamIdentifier() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let selfCode = code else {
            return nil
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(selfCode, [], &staticCode) == errSecSuccess, let sCode = staticCode else {
            return nil
        }
        var infoCF: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(sCode, flags, &infoCF) == errSecSuccess,
              let info = infoCF as? [String: Any] else {
            return nil
        }
        return info[kSecCodeInfoTeamIdentifier as String] as? String
    }
}
