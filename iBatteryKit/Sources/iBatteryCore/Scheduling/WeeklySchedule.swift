// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

/// Evaluates weekly schedule rules against real time.
///
/// All computations are performed with the supplied `Calendar`, so the
/// system time zone and daylight saving time are respected:
/// - A start/end time that does not exist on a given day (spring-forward gap)
///   resolves to the next valid time.
/// - A repeated time (fall-back overlap) resolves to its first occurrence.
public struct WeeklyScheduleEvaluator: Sendable {
    public var calendar: Calendar

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    /// Concrete occurrences of enabled rules overlapping the window
    /// [date - 1 day, date + 8 days]. Sorted by start date.
    public func occurrences(of rules: [ScheduleRule], around date: Date) -> [RuleOccurrence] {
        let today = calendar.startOfDay(for: date)
        var result: [RuleOccurrence] = []
        for offset in -1...8 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let weekdayNumber = calendar.component(.weekday, from: day)
            guard let weekday = Weekday(rawValue: weekdayNumber) else { continue }
            for rule in rules where rule.isEnabled && rule.weekdays.contains(weekday) {
                if let interval = interval(for: rule, onDayStarting: day) {
                    result.append(RuleOccurrence(rule: rule, interval: interval))
                }
            }
        }
        return result.sorted { lhs, rhs in
            lhs.interval.start == rhs.interval.start
                ? lhs.rule.id.uuidString < rhs.rule.id.uuidString
                : lhs.interval.start < rhs.interval.start
        }
    }

    /// The rule occurrence active at `date`, if any. Intervals are half-open
    /// `[start, end)`. If (invalid, legacy) overlapping rules are active at
    /// the same time, the most recently started one wins deterministically.
    public func activeOccurrence(of rules: [ScheduleRule], at date: Date) -> RuleOccurrence? {
        occurrences(of: rules, around: date)
            .filter { $0.interval.start <= date && date < $0.interval.end }
            .last
    }

    /// The next occurrence that starts strictly after `date`.
    public func nextOccurrence(of rules: [ScheduleRule], after date: Date) -> RuleOccurrence? {
        occurrences(of: rules, around: date).first { $0.interval.start > date }
    }

    /// The next instant after `date` at which the active rule may change.
    public func nextTransition(of rules: [ScheduleRule], after date: Date) -> Date? {
        let boundaries = occurrences(of: rules, around: date)
            .flatMap { [$0.interval.start, $0.interval.end] }
            .filter { $0 > date }
        return boundaries.min()
    }

    func interval(for rule: ScheduleRule, onDayStarting day: Date) -> DateInterval? {
        guard rule.start != rule.end,
              let start = wallClockDate(rule.start, on: day),
              let endDay = rule.crossesMidnight ? calendar.date(byAdding: .day, value: 1, to: day) : day,
              let end = wallClockDate(rule.end, on: endDay),
              end > start
        else { return nil }
        return DateInterval(start: start, end: end)
    }

    private func wallClockDate(_ time: TimeOfDay, on day: Date) -> Date? {
        calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day,
                      matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
    }
}

/// Problems that prevent a schedule rule from being saved.
public enum ScheduleValidationIssue: Equatable, Sendable {
    case noWeekdays
    case zeroDuration
    case unsupportedLimit(Int)
    case overlaps(with: UUID)
}

/// Validates rules in abstract "week minutes" (0..<10080, Monday 00:00 = 0),
/// which makes overlap detection independent of time zones and DST.
public enum ScheduleValidator {
    static let minutesPerDay = 24 * 60
    static let minutesPerWeek = 7 * minutesPerDay

    /// Validates `rule` against `others` (the rule itself, matched by id, is ignored).
    public static func validate(_ rule: ScheduleRule, against others: [ScheduleRule], allowedLimits: ClosedRange<Int> = 50...100) -> [ScheduleValidationIssue] {
        var issues: [ScheduleValidationIssue] = []
        if rule.weekdays.isEmpty { issues.append(.noWeekdays) }
        if rule.start == rule.end { issues.append(.zeroDuration) }
        if !allowedLimits.contains(rule.targetLimit) { issues.append(.unsupportedLimit(rule.targetLimit)) }
        guard rule.isEnabled, !rule.weekdays.isEmpty, rule.start != rule.end else { return issues }

        let mine = segments(of: rule)
        for other in others where other.id != rule.id && other.isEnabled && other.start != other.end {
            let theirs = segments(of: other)
            let overlapping = mine.contains { a in theirs.contains { b in a.lowerBound < b.upperBound && b.lowerBound < a.upperBound } }
            if overlapping { issues.append(.overlaps(with: other.id)) }
        }
        return issues
    }

    /// Returns all pairs of enabled rules that overlap.
    public static func overlappingPairs(in rules: [ScheduleRule]) -> [(UUID, UUID)] {
        var pairs: [(UUID, UUID)] = []
        for (i, rule) in rules.enumerated() {
            for issue in validate(rule, against: Array(rules[(i + 1)...]), allowedLimits: Int.min...Int.max) {
                if case let .overlaps(other) = issue { pairs.append((rule.id, other)) }
            }
        }
        return pairs
    }

    static func segments(of rule: ScheduleRule) -> [Range<Int>] {
        rule.weekdays.flatMap { day -> [Range<Int>] in
            let start = day.mondayBasedIndex * minutesPerDay + rule.start.minutesSinceMidnight
            let end = start + rule.nominalDurationMinutes
            if end <= minutesPerWeek { return [start..<end] }
            return [start..<minutesPerWeek, 0..<(end - minutesPerWeek)]
        }
    }
}
