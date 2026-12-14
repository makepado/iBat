// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import XCTest
import iBatteryCore
@testable import iBattery

@MainActor
final class LocalizationRuntimeTests: XCTestCase {
    func testSwitchingLanguagesUpdatesEffectiveLocaleAndStrings() {
        let manager = LocalizationManager(language: .english, bundle: Bundle(for: AppDelegate.self))
        XCTAssertEqual(manager.effectiveLocale.identifier, "en")
        XCTAssertEqual(L10n.boostStart(manager), "Boost to 100%")

        manager.language = .korean
        XCTAssertEqual(manager.effectiveLocale.identifier, "ko")
        XCTAssertEqual(L10n.boostStart(manager), "100%까지 부스트")

        manager.language = .japanese
        XCTAssertEqual(manager.effectiveLocale.identifier, "ja")
        XCTAssertEqual(L10n.boostStart(manager), "100% までブースト")
    }

    func testAllUnsupportedReasonsProduceNonEmptyLocalizedStrings() {
        let manager = LocalizationManager(language: .korean, bundle: Bundle(for: AppDelegate.self))
        let reasons: [UnsupportedReason] = [
            .noBattery, .notAppleSilicon, .unsupportedFirmware, .controlRejected,
            .controlDisabled, .helperUnavailable, .helperRequiresApproval, .unsignedBuild,
        ]
        for reason in reasons {
            XCTAssertFalse(L10n.unsupportedMessage(reason, manager).isEmpty)
        }
    }
}
