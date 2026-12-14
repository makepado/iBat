// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import AppKit
import Foundation
import iBatteryCore

/// Observes system sleep/wake, clock changes, time zone changes, and day boundaries
/// and forwards them to `ChargingCoordinator`.
@MainActor
public final class SystemPowerObserver {
    private var workspaceTokens: [NSObjectProtocol] = []
    private var defaultTokens: [NSObjectProtocol] = []

    public init() {}

    public func start(coordinator: ChargingCoordinator) {
        stop()

        let wsCenter = NSWorkspace.shared.notificationCenter
        workspaceTokens.append(
            wsCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
                Task { @MainActor in
                    await coordinator.prepareForSleep()
                }
            }
        )
        workspaceTokens.append(
            wsCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
                Task { @MainActor in
                    await coordinator.systemDidWake()
                }
            }
        )

        let defCenter = NotificationCenter.default
        let timeNotifications: [Notification.Name] = [
            .NSSystemClockDidChange,
            .NSSystemTimeZoneDidChange,
            .NSCalendarDayChanged,
        ]
        for name in timeNotifications {
            defaultTokens.append(
                defCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated {
                        coordinator.significantTimeChange()
                    }
                }
            )
        }
    }

    public func stop() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        for token in workspaceTokens { wsCenter.removeObserver(token) }
        workspaceTokens.removeAll()

        let defCenter = NotificationCenter.default
        for token in defaultTokens { defCenter.removeObserver(token) }
        defaultTokens.removeAll()
    }
}
