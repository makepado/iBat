// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import ServiceManagement

/// Read-only device and build diagnostics displayed in Compatibility & About views.
public struct DeviceDiagnostics: Equatable, Sendable {
    public let modelIdentifier: String
    public let architecture: String
    public let macOSVersion: String
    public let appVersion: String
    public let buildNumber: String
    public let signingTeamID: String?

    public static func current() -> DeviceDiagnostics {
        let model = sysctlString("hw.model") ?? "Mac"
        #if arch(arm64)
        let arch = "Apple Silicon (arm64)"
        #else
        let arch = "Intel (x86_64)"
        #endif
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osVersion = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        let info = Bundle.main.infoDictionary
        let appVersion = (info?["CFBundleShortVersionString"] as? String) ?? "0.1.0"
        let buildNumber = (info?["CFBundleVersion"] as? String) ?? "1"
        let teamID = MacBatteryController.readOwnTeamIdentifier()
        return DeviceDiagnostics(
            modelIdentifier: model,
            architecture: arch,
            macOSVersion: osVersion,
            appVersion: appVersion,
            buildNumber: buildNumber,
            signingTeamID: teamID
        )
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else {
            return nil
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else {
            return nil
        }
        return String(cString: buffer)
    }
}
