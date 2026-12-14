// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import iBatteryCore

/// Focused service facade over battery status, capabilities, and hardware state.
@MainActor
public final class BatteryMonitor {
    private let coordinator: ChargingCoordinator

    public init(coordinator: ChargingCoordinator) {
        self.coordinator = coordinator
    }

    public var status: BatteryStatus? { coordinator.state.battery }
    public var capabilities: HardwareCapabilities { coordinator.state.capabilities }
    public var hardwareState: HardwareLimitState { coordinator.state.hardware }
    public var policy: ChargePolicy { coordinator.state.policy }
    public var targetLimit: Int? { coordinator.state.targetLimit }
    public var defaultLimit: Int { coordinator.state.settings.defaultLimit }

    public func setDefaultLimit(_ limit: Int) {
        coordinator.setDefaultLimit(limit)
    }

    public func retryHardware() {
        coordinator.retryHardware()
    }

    public func refreshCapabilities() async {
        await coordinator.refreshCapabilities()
    }
}
