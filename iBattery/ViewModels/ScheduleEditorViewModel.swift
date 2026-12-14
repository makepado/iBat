// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import Observation
import iBatteryCore

/// Draft state and live overlap/constraint validation for adding or editing a weekly rule.
@MainActor
@Observable
public final class ScheduleEditorViewModel {
    public let existingID: UUID?
    public var isEnabled: Bool
    public var weekdays: Set<Weekday>
    public var startDate: Date
    public var endDate: Date
    public var targetLimit: Int

    private let existingRules: [ScheduleRule]
    private let calendar: Calendar

    public init(rule: ScheduleRule? = nil, existingRules: [ScheduleRule], calendar: Calendar = .autoupdatingCurrent) {
        self.existingID = rule?.id
        self.existingRules = existingRules
        self.calendar = calendar
        self.isEnabled = rule?.isEnabled ?? true
        self.weekdays = rule?.weekdays ?? [.saturday]
        self.targetLimit = rule?.targetLimit ?? 100

        let start = rule?.start ?? TimeOfDay(hour: 7, minute: 0)
        let end = rule?.end ?? TimeOfDay(hour: 11, minute: 0)
        self.startDate = Self.makeTimeDate(start, calendar: calendar)
        self.endDate = Self.makeTimeDate(end, calendar: calendar)
    }

    public var isEditing: Bool { existingID != nil }

    public var draftRule: ScheduleRule {
        ScheduleRule(
            id: existingID ?? UUID(),
            isEnabled: isEnabled,
            weekdays: weekdays,
            start: Self.timeOfDay(from: startDate, calendar: calendar),
            end: Self.timeOfDay(from: endDate, calendar: calendar),
            targetLimit: targetLimit
        )
    }

    public var crossesMidnight: Bool {
        draftRule.crossesMidnight
    }

    public var validationIssues: [ScheduleValidationIssue] {
        ScheduleValidator.validate(draftRule, against: existingRules)
    }

    public var canSave: Bool {
        validationIssues.isEmpty
    }

    public func toggleWeekday(_ day: Weekday) {
        if weekdays.contains(day) {
            weekdays.remove(day)
        } else {
            weekdays.insert(day)
        }
    }

    private static func makeTimeDate(_ time: TimeOfDay, calendar: Calendar) -> Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 1
        components.day = 1
        components.hour = time.hour
        components.minute = time.minute
        return calendar.date(from: components) ?? Date()
    }

    private static func timeOfDay(from date: Date, calendar: Calendar) -> TimeOfDay {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return TimeOfDay(hour: components.hour ?? 0, minute: components.minute ?? 0)
    }
}
