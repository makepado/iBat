// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import ServiceManagement

/// Manages launch-at-login registration via `SMAppService.mainApp`.
@MainActor
public final class LaunchAtLoginService {
    public init() {}

    public var isEnabled: Bool {
        guard Self.canUseSMAppService else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    public var status: SMAppService.Status {
        guard Self.canUseSMAppService else { return .notRegistered }
        return SMAppService.mainApp.status
    }

    public func setEnabled(_ enabled: Bool) throws {
        guard Self.canUseSMAppService else { return }
        if enabled {
            if SMAppService.mainApp.status != .enabled {
                try SMAppService.mainApp.register()
            }
        } else {
            if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
                try SMAppService.mainApp.unregister()
            }
        }
    }

    private static var canUseSMAppService: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }
}
