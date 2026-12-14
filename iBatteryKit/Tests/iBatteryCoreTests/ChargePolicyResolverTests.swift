// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import XCTest
@testable import iBatteryCore

final class ChargePolicyResolverTests: XCTestCase {
    let cal = TestTime.calendar()

    private func resolve(default limit: Int, rules: [ScheduleRule] = [], boost: Bool = false, at date: Date) -> ChargePolicy {
        ChargePolicyResolver.resolve(.init(defaultLimit: limit, rules: rules, boostEngaged: boost, now: date, calendar: cal))
    }

    func testDefault80Policy() {
        let p = resolve(default: 80, at: TestTime.date(2026, 12, 14, 9))
        XCTAssertEqual(p.requestedLimit, 80)
        XCTAssertEqual(p.source, .defaultLimit)
        XCTAssertNil(p.nextTransition)
    }

    func testDefault60Policy() {
        let p = resolve(default: 60, at: TestTime.date(2026, 12, 14, 9))
        XCTAssertEqual(p.requestedLimit, 60)
    }

    func testScheduleOverridesDefault() {
        let rule = ScheduleRule.saturdayMorning()
        let p = resolve(default: 60, rules: [rule], at: TestTime.date(2026, 12, 12, 8))
        XCTAssertEqual(p.requestedLimit, 100)
        XCTAssertEqual(p.source, .schedule(rule))
        XCTAssertEqual(p.nextTransition, TestTime.date(2026, 12, 12, 11))
    }

    func testBoostOverridesScheduleAndDefault() {
        let rule = ScheduleRule.sundayMorning()
        let p = resolve(default: 60, rules: [rule], boost: true, at: TestTime.date(2026, 12, 13, 9))
        XCTAssertEqual(p.requestedLimit, 100)
        XCTAssertEqual(p.source, .boost)
        XCTAssertEqual(p.activeOccurrence?.rule.id, rule.id, "Active rule is still reported while Boost overrides it")
    }

    func testExampleWeekFromSpecification() {
        let rules = [ScheduleRule.saturdayMorning(), ScheduleRule.sundayMorning()]
        XCTAssertEqual(resolve(default: 60, rules: rules, at: TestTime.date(2026, 12, 12, 6, 59)).requestedLimit, 60)
        XCTAssertEqual(resolve(default: 60, rules: rules, at: TestTime.date(2026, 12, 12, 7, 0)).requestedLimit, 100)
        XCTAssertEqual(resolve(default: 60, rules: rules, at: TestTime.date(2026, 12, 12, 11, 0)).requestedLimit, 60, "End is exclusive")
        XCTAssertEqual(resolve(default: 60, rules: rules, at: TestTime.date(2026, 12, 13, 9, 30)).requestedLimit, 90)
        XCTAssertEqual(resolve(default: 60, rules: rules, at: TestTime.date(2026, 12, 14, 9, 30)).requestedLimit, 60)
    }

    func testDisabledRuleIgnored() {
        var rule = ScheduleRule.saturdayMorning()
        rule.isEnabled = false
        XCTAssertEqual(resolve(default: 70, rules: [rule], at: TestTime.date(2026, 12, 12, 8)).requestedLimit, 70)
    }

    func testDeterministic() {
        let rules = [ScheduleRule.saturdayMorning(), ScheduleRule.sundayMorning()]
        let date = TestTime.date(2026, 12, 12, 8)
        XCTAssertEqual(resolve(default: 60, rules: rules, at: date), resolve(default: 60, rules: rules, at: date))
    }
}

final class HardwareCapabilitiesTests: XCTestCase {
    func testNearestSupportedLimitRoundsTiesUp() {
        let caps = HardwareCapabilities(mode: .readWrite, supportedLimits: [80, 85, 90, 95, 100], backendIdentifier: "t")
        XCTAssertEqual(caps.nearestSupportedLimit(to: 60), 80)
        XCTAssertEqual(caps.nearestSupportedLimit(to: 82), 80)
        XCTAssertEqual(caps.nearestSupportedLimit(to: 83), 85)
        XCTAssertEqual(caps.nearestSupportedLimit(to: 100), 100)
    }

    func testReadOnlyHasNoLimits() {
        let caps = HardwareCapabilities.readOnly(.unsupportedFirmware)
        XCTAssertTrue(caps.supportedLimits.isEmpty)
        XCTAssertNil(caps.nearestSupportedLimit(to: 80))
    }

    func testStandardLimits() {
        XCTAssertEqual(HardwareCapabilities.standardLimits.first, 50)
        XCTAssertEqual(HardwareCapabilities.standardLimits.last, 100)
        XCTAssertTrue(HardwareCapabilities.standardLimits.contains(60))
        XCTAssertEqual(HardwareCapabilities.standardLimits.count, 11)
    }
}
