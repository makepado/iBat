// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

/// Where the currently effective charge limit comes from.
public enum PolicySource: Equatable, Sendable {
    case boost
    case schedule(ScheduleRule)
    case defaultLimit
}

/// The result of policy resolution. This is *intent*, not hardware state.
public struct ChargePolicy: Equatable, Sendable {
    /// The limit requested by policy, before mapping to hardware-supported values.
    public var requestedLimit: Int
    public var source: PolicySource
    /// The schedule occurrence that is active right now, if any (even when
    /// Boost overrides it), so the UI can display it.
    public var activeOccurrence: RuleOccurrence?
    /// The next instant at which the policy may change because of the schedule.
    public var nextTransition: Date?

    public init(requestedLimit: Int, source: PolicySource, activeOccurrence: RuleOccurrence?, nextTransition: Date?) {
        self.requestedLimit = requestedLimit
        self.source = source
        self.activeOccurrence = activeOccurrence
        self.nextTransition = nextTransition
    }
}

/// The single place that decides the effective charge limit.
///
/// Priority:
/// 1. Active (or starting) Boost → 100%
/// 2. Active weekly schedule rule → rule target
/// 3. Default charge limit
///
/// The resolver is a pure function: identical inputs always produce
/// identical output, which keeps charging behaviour predictable and testable.
public enum ChargePolicyResolver {
    public struct Input: Sendable {
        public var defaultLimit: Int
        public var rules: [ScheduleRule]
        public var boostEngaged: Bool
        public var now: Date
        public var calendar: Calendar

        public init(defaultLimit: Int, rules: [ScheduleRule], boostEngaged: Bool, now: Date, calendar: Calendar) {
            self.defaultLimit = defaultLimit
            self.rules = rules
            self.boostEngaged = boostEngaged
            self.now = now
            self.calendar = calendar
        }
    }

    public static func resolve(_ input: Input) -> ChargePolicy {
        let evaluator = WeeklyScheduleEvaluator(calendar: input.calendar)
        let active = evaluator.activeOccurrence(of: input.rules, at: input.now)
        let next = evaluator.nextTransition(of: input.rules, after: input.now)

        if input.boostEngaged {
            return ChargePolicy(requestedLimit: 100, source: .boost, activeOccurrence: active, nextTransition: next)
        }
        if let active {
            return ChargePolicy(requestedLimit: clamp(active.rule.targetLimit), source: .schedule(active.rule), activeOccurrence: active, nextTransition: next)
        }
        return ChargePolicy(requestedLimit: clamp(input.defaultLimit), source: .defaultLimit, activeOccurrence: nil, nextTransition: next)
    }

    static func clamp(_ value: Int) -> Int { min(max(value, UserSettings.limitRange.lowerBound), UserSettings.limitRange.upperBound) }
}
