// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import iBatteryCore

/// Service facade managing Boost activation and cancellation through `ChargingCoordinator`.
@MainActor
public final class BoostManager {
    private let coordinator: ChargingCoordinator

    public init(coordinator: ChargingCoordinator) {
        self.coordinator = coordinator
    }

    public var phase: BoostPhase { coordinator.state.boost }

    public var canStartBoost: Bool {
        guard case .inactive = coordinator.state.boost,
              coordinator.state.capabilities.mode.canControl,
              let battery = coordinator.state.battery,
              !battery.isFull else {
            return false
        }
        return true
    }

    @discardableResult
    public func startBoost() -> BoostStartResult {
        coordinator.startBoost()
    }

    public func cancelBoost() {
        coordinator.cancelBoost()
    }
}
