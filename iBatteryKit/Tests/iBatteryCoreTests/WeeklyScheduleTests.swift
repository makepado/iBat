// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import XCTest
@testable import iBatteryCore

final class WeeklyScheduleTests: XCTestCase {
    func testScheduleExpiration() {
        let eval = WeeklyScheduleEvaluator(calendar: TestTime.calendar())
        let rule = ScheduleRule.saturdayMorning()
        XCTAssertNotNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 12, 10, 59)))
        XCTAssertNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 12, 11, 0)))
    }

    func testCrossingMidnight() {
        let eval = WeeklyScheduleEvaluator(calendar: TestTime.calendar())
        // Friday 22:00 – Saturday 06:00
        let rule = ScheduleRule(weekdays: [.friday], start: TimeOfDay(hour: 22, minute: 0), end: TimeOfDay(hour: 6, minute: 0), targetLimit: 100)
        XCTAssertTrue(rule.crossesMidnight)
        XCTAssertNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 11, 21, 59)))
        XCTAssertNotNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 11, 23, 0)))
        XCTAssertNotNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 12, 5, 59)), "Still active on Saturday morning")
        XCTAssertNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 12, 6, 0)))
        XCTAssertNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 12, 23, 0)), "Does not start on Saturday")
    }

    func testCrossingMidnightAtWeekBoundary() {
        let eval = WeeklyScheduleEvaluator(calendar: TestTime.calendar())
        // Saturday 23:00 – Sunday 01:00
        let rule = ScheduleRule(weekdays: [.saturday], start: TimeOfDay(hour: 23, minute: 0), end: TimeOfDay(hour: 1, minute: 0), targetLimit: 90)
        XCTAssertNotNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 13, 0, 30)))
    }

    func testMultipleWeekdays() {
        let eval = WeeklyScheduleEvaluator(calendar: TestTime.calendar())
        let rule = ScheduleRule(weekdays: [.monday, .wednesday], start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 17, minute: 0), targetLimit: 70)
        XCTAssertNotNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 14, 12)))   // Monday
        XCTAssertNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 15, 12)))      // Tuesday
        XCTAssertNotNil(eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 12, 16, 12)))   // Wednesday
    }

    func testNextOccurrenceAndTransition() {
        let eval = WeeklyScheduleEvaluator(calendar: TestTime.calendar())
        let rules = [ScheduleRule.saturdayMorning(), ScheduleRule.sundayMorning()]
        let monday = TestTime.date(2026, 12, 14, 9)
        let next = eval.nextOccurrence(of: rules, after: monday)
        XCTAssertEqual(next?.rule.id, rules[0].id)
        XCTAssertEqual(next?.interval.start, TestTime.date(2026, 12, 19, 7))
        XCTAssertEqual(eval.nextTransition(of: rules, after: monday), TestTime.date(2026, 12, 19, 7))
        XCTAssertEqual(eval.nextTransition(of: rules, after: TestTime.date(2026, 12, 19, 8)), TestTime.date(2026, 12, 19, 11))
    }

    func testNoRulesNoTransition() {
        let eval = WeeklyScheduleEvaluator(calendar: TestTime.calendar())
        XCTAssertNil(eval.nextTransition(of: [], after: Date()))
        XCTAssertNil(eval.nextOccurrence(of: [], after: Date()))
    }

    func testRespectsTimeZone() {
        let rule = ScheduleRule.saturdayMorning()
        // 08:00 in Seoul on Saturday is 23:00 UTC on Friday.
        let instant = TestTime.date(2026, 12, 12, 8, tz: "Asia/Seoul")
        XCTAssertNotNil(WeeklyScheduleEvaluator(calendar: TestTime.calendar("Asia/Seoul")).activeOccurrence(of: [rule], at: instant))
        XCTAssertNil(WeeklyScheduleEvaluator(calendar: TestTime.calendar("UTC")).activeOccurrence(of: [rule], at: instant))
    }

    func testDaylightSavingSpringForward() {
        // US DST starts Sunday 2026-03-08 at 02:00 → 03:00 in Los Angeles.
        let tz = "America/Los_Angeles"
        let eval = WeeklyScheduleEvaluator(calendar: TestTime.calendar(tz))
        let rule = ScheduleRule(weekdays: [.sunday], start: TimeOfDay(hour: 1, minute: 0), end: TimeOfDay(hour: 4, minute: 0), targetLimit: 100)
        let occ = eval.activeOccurrence(of: [rule], at: TestTime.date(2026, 3, 8, 3, 30, tz: tz))
        XCTAssertNotNil(occ)
        XCTAssertEqual(occ?.interval.duration, 2 * 3600, "01:00–04:00 is only two real hours on spring-forward day")

        // A rule starting inside the non-existent hour starts at the next valid time.
        let gapRule = ScheduleRule(weekdays: [.sunday], start: TimeOfDay(hour: 2, minute: 30), end: TimeOfDay(hour: 5, minute: 0), targetLimit: 90)
        let gapOcc = eval.nextOccurrence(of: [gapRule], after: TestTime.date(2026, 3, 8, 0, 0, tz: tz))
        XCTAssertNotNil(gapOcc)
        XCTAssertEqual(gapOcc.map { TestTime.calendar(tz).component(.hour, from: $0.interval.start) }, 3)
    }

    func testDaylightSavingFallBack() {
        // US DST ends Sunday 2026-11-01 at 02:00 → 01:00 in Los Angeles.
        let tz = "America/Los_Angeles"
        let eval = WeeklyScheduleEvaluator(calendar: TestTime.calendar(tz))
        let rule = ScheduleRule(weekdays: [.sunday], start: TimeOfDay(hour: 0, minute: 0), end: TimeOfDay(hour: 3, minute: 0), targetLimit: 100)
        let occ = eval.nextOccurrence(of: [rule], after: TestTime.date(2026, 10, 31, 12, 0, tz: tz))
        XCTAssertEqual(occ?.interval.duration, 4 * 3600, "00:00–03:00 spans four real hours on fall-back day")
    }

    func testWeekdayOrderingFollowsCalendar() {
        XCTAssertEqual(Weekday.ordered(for: TestTime.calendar(firstWeekday: 1)).first, .sunday)
        XCTAssertEqual(Weekday.ordered(for: TestTime.calendar(firstWeekday: 2)).first, .monday)
        XCTAssertEqual(Weekday.ordered(for: TestTime.calendar(firstWeekday: 2)).last, .sunday)
    }
}

final class ScheduleValidatorTests: XCTestCase {
    func testValidRule() {
        XCTAssertEqual(ScheduleValidator.validate(.saturdayMorning(), against: []), [])
    }

    func testRejectsEmptyWeekdaysAndZeroDuration() {
        let rule = ScheduleRule(weekdays: [], start: TimeOfDay(hour: 8, minute: 0), end: TimeOfDay(hour: 8, minute: 0), targetLimit: 80)
        let issues = ScheduleValidator.validate(rule, against: [])
        XCTAssertTrue(issues.contains(.noWeekdays))
        XCTAssertTrue(issues.contains(.zeroDuration))
    }

    func testRejectsLimitOutOfRange() {
        let rule = ScheduleRule(weekdays: [.monday], start: TimeOfDay(hour: 8, minute: 0), end: TimeOfDay(hour: 9, minute: 0), targetLimit: 40)
        XCTAssertEqual(ScheduleValidator.validate(rule, against: []), [.unsupportedLimit(40)])
    }

    func testDetectsOverlap() {
        let a = ScheduleRule.saturdayMorning()
        let b = ScheduleRule(weekdays: [.saturday, .monday], start: TimeOfDay(hour: 10, minute: 30), end: TimeOfDay(hour: 12, minute: 0), targetLimit: 90)
        XCTAssertEqual(ScheduleValidator.validate(b, against: [a]), [.overlaps(with: a.id)])
    }

    func testAdjacentRulesDoNotOverlap() {
        let a = ScheduleRule.saturdayMorning()
        let b = ScheduleRule(weekdays: [.saturday], start: TimeOfDay(hour: 11, minute: 0), end: TimeOfDay(hour: 12, minute: 0), targetLimit: 90)
        XCTAssertEqual(ScheduleValidator.validate(b, against: [a]), [])
    }

    func testOverlapAcrossMidnightAndWeekWrap() {
        // Sunday 23:00–02:00 wraps into Monday; Monday 01:00–03:00 overlaps it.
        let a = ScheduleRule(weekdays: [.sunday], start: TimeOfDay(hour: 23, minute: 0), end: TimeOfDay(hour: 2, minute: 0), targetLimit: 100)
        let b = ScheduleRule(weekdays: [.monday], start: TimeOfDay(hour: 1, minute: 0), end: TimeOfDay(hour: 3, minute: 0), targetLimit: 90)
        XCTAssertEqual(ScheduleValidator.validate(b, against: [a]), [.overlaps(with: a.id)])
        XCTAssertEqual(ScheduleValidator.overlappingPairs(in: [a, b]).count, 1)
    }

    func testDisabledRulesDoNotConflict() {
        var a = ScheduleRule.saturdayMorning()
        a.isEnabled = false
        let b = ScheduleRule.saturdayMorning(limit: 90)
        XCTAssertEqual(ScheduleValidator.validate(b, against: [a]), [])
    }

    func testEditingRuleDoesNotConflictWithItself() {
        var a = ScheduleRule.saturdayMorning()
        let others = [a]
        a.targetLimit = 95
        XCTAssertEqual(ScheduleValidator.validate(a, against: others), [])
    }
}
