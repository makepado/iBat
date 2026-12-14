// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import XCTest
import iBatteryCore
@testable import iBattery

@MainActor
final class AppViewModelTests: XCTestCase {
    func testSimulationModeUsesSimulatedControllerAndRestoresOnLimitChange() async {
        let storage = InMemoryStorage()
        let clock = ManualClock(now: Date(timeIntervalSince1970: 1_700_000_000))
        let mock = MockBatteryController(
            status: BatteryStatus(percentage: 60, isPluggedIn: true, isCharging: false),
            clock: clock
        )
        let vm = AppViewModel(
            store: SettingsStore(storage: storage),
            clock: clock,
            scheduler: clock,
            simulationMode: true,
            hardwareFactory: { _, _ in mock }
        )

        await vm.start()
        try? await Task.sleep(for: .milliseconds(50))

        XCTAssertTrue(vm.isSimulationMode)
        XCTAssertTrue(vm.state.capabilities.isSimulated)
        XCTAssertEqual(vm.state.hardware.confirmedLimit, 80)

        vm.setDefaultLimit(60)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(vm.state.hardware.confirmedLimit, 60)

        vm.startBoost()
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(vm.state.boost.isActive)
        XCTAssertEqual(vm.state.hardware.confirmedLimit, 100)

        mock.simulate(BatteryStatus(percentage: 100, isPluggedIn: true, isCharging: false, isFullyCharged: true))
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(vm.state.boost, .inactive)
        XCTAssertEqual(vm.state.hardware.confirmedLimit, 60)
    }

    func testScheduleEditorRejectsEmptyWeekdaysAndZeroDuration() {
        let editor = ScheduleEditorViewModel(rule: nil, existingRules: [])
        editor.weekdays = []
        XCTAssertFalse(editor.canSave)
        XCTAssertTrue(editor.validationIssues.contains(.noWeekdays))

        editor.weekdays = [.monday]
        editor.endDate = editor.startDate
        XCTAssertFalse(editor.canSave)
        XCTAssertTrue(editor.validationIssues.contains(.zeroDuration))
    }

    func testHelperConstantsAreConsistent() {
        XCTAssertEqual(HelperConstants.appBundleID, "io.github.makepado.iBattery")
        XCTAssertEqual(HelperConstants.machServiceName, "io.github.makepado.iBattery.helper")
        XCTAssertEqual(HelperConstants.daemonPlistName, "io.github.makepado.iBattery.helper.plist")
    }
}
