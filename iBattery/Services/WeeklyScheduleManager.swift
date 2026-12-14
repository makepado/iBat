// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import iBatteryCore

/// Service facade for weekly recurring charging rules.
@MainActor
public final class WeeklyScheduleManager {
    private let coordinator: ChargingCoordinator

    public init(coordinator: ChargingCoordinator) {
        self.coordinator = coordinator
    }

    public var rules: [ScheduleRule] { coordinator.state.settings.rules }
    public var activeOccurrence: RuleOccurrence? { coordinator.state.policy.activeOccurrence }
    public var nextOccurrence: RuleOccurrence? { coordinator.state.nextOccurrence }

    @discardableResult
    public func save(_ rule: ScheduleRule) -> RuleChangeResult {
        coordinator.saveRule(rule)
    }

    @discardableResult
    public func setEnabled(id: UUID, enabled: Bool) -> RuleChangeResult {
        coordinator.setRuleEnabled(id: id, enabled: enabled)
    }

    public func delete(id: UUID) {
        coordinator.deleteRule(id: id)
    }

    public func validate(_ rule: ScheduleRule) -> [ScheduleValidationIssue] {
        ScheduleValidator.validate(rule, against: rules)
    }
}
