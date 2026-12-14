// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import AppKit
import Foundation
import ServiceManagement

/// Registers and monitors the privileged LaunchDaemon helper via `SMAppService.daemon`.
@MainActor
public final class HelperInstallationService {
    public init() {}

    public var status: SMAppService.Status {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            return .notRegistered
        }
        return SMAppService.daemon(plistName: HelperConstants.daemonPlistName).status
    }

    public func install() throws {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        let service = SMAppService.daemon(plistName: HelperConstants.daemonPlistName)
        try service.register()
    }

    public func uninstall() async throws {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        let service = SMAppService.daemon(plistName: HelperConstants.daemonPlistName)
        try await service.unregister()
    }

    public func openLoginItemsSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
