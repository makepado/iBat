// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

/// Day of the week, using `Calendar` weekday numbering (Sunday = 1).
public enum Weekday: Int, Codable, CaseIterable, Comparable, Sendable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    public static func < (lhs: Weekday, rhs: Weekday) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Weekdays ordered according to the calendar's first weekday
    /// (e.g. Monday-first in most of Europe, Sunday-first in the US/Japan).
    public static func ordered(for calendar: Calendar) -> [Weekday] {
        let first = calendar.firstWeekday
        return (0..<7).compactMap { Weekday(rawValue: (first - 1 + $0) % 7 + 1) }
    }

    /// Zero-based index with Monday = 0, used for week-minute arithmetic.
    var mondayBasedIndex: Int { (rawValue + 5) % 7 }
}

/// A wall-clock time of day, independent of date and time zone.
public struct TimeOfDay: Codable, Hashable, Comparable, Sendable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    public var minutesSinceMidnight: Int { hour * 60 + minute }

    public static func < (lhs: TimeOfDay, rhs: TimeOfDay) -> Bool {
        lhs.minutesSinceMidnight < rhs.minutesSinceMidnight
    }
}

/// A recurring weekly charging rule.
///
/// `weekdays` are the days on which the rule *starts*. A rule whose end time
/// is earlier than its start time crosses midnight and ends on the following
/// day (e.g. Friday 22:00–06:00 ends Saturday 06:00).
public struct ScheduleRule: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var isEnabled: Bool
    public var weekdays: Set<Weekday>
    public var start: TimeOfDay
    public var end: TimeOfDay
    public var targetLimit: Int

    public init(id: UUID = UUID(), isEnabled: Bool = true, weekdays: Set<Weekday>, start: TimeOfDay, end: TimeOfDay, targetLimit: Int) {
        self.id = id
        self.isEnabled = isEnabled
        self.weekdays = weekdays
        self.start = start
        self.end = end
        self.targetLimit = targetLimit
    }

    public var crossesMidnight: Bool { end < start }

    /// Duration in minutes of wall-clock time (ignoring DST shifts).
    public var nominalDurationMinutes: Int {
        let d = end.minutesSinceMidnight - start.minutesSinceMidnight
        return d > 0 ? d : d + 24 * 60
    }
}

/// A concrete occurrence of a rule in real time.
public struct RuleOccurrence: Equatable, Sendable {
    public var rule: ScheduleRule
    public var interval: DateInterval

    public init(rule: ScheduleRule, interval: DateInterval) {
        self.rule = rule
        self.interval = interval
    }
}
