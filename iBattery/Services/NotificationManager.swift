// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import UserNotifications
import iBatteryCore

/// Delivers localized native notifications for key charging lifecycle events
/// when running as a proper `.app` bundle.
@MainActor
public final class NotificationManager {
    private let localization: LocalizationManager
    private var requestedAuthorization = false

    public init(localization: LocalizationManager) {
        self.localization = localization
    }

    public func deliver(_ event: CoordinatorEvent, restoredLimit: Int) {
        guard Self.isAvailableInCurrentProcess else { return }

        let content = UNMutableNotificationContent()
        switch event {
        case .boostCompleted:
            content.title = L10n.notificationBoostCompletedTitle(localization)
            content.body = L10n.notificationBoostCompletedBody(restoredLimit, localization)
        case let .boostFailed(error):
            content.title = L10n.notificationBoostFailedTitle(localization)
            content.body = L10n.hardwareError(error, localization)
        case let .hardwareFailed(error):
            content.title = L10n.notificationHardwareFailedTitle(localization)
            content.body = L10n.hardwareError(error, localization)
        }
        content.sound = .default

        Task {
            let center = UNUserNotificationCenter.current()
            if !requestedAuthorization {
                requestedAuthorization = true
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
            let request = UNNotificationRequest(
                identifier: "iBattery.\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
            try? await center.add(request)
        }
    }

    private static var isAvailableInCurrentProcess: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
            && Bundle.main.bundleIdentifier != nil
            && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
    }
}
