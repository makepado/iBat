// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

public enum HelperConstants {
    public static let appBundleID = "io.github.makepado.iBattery"
    public static let machServiceName = "io.github.makepado.iBattery.helper"
    public static let daemonPlistName = "io.github.makepado.iBattery.helper.plist"
    public static let protocolVersion = 1
}

/// Narrowly scoped XPC interface exposed by the privileged helper.
///
/// The helper accepts only boolean charge-gate reads/writes and default
/// restoration. It never accepts arbitrary SMC key names, shell commands,
/// or file paths.
@objc public protocol HelperXPCProtocol {
    func probeCapabilities(
        reply: @escaping (_ supported: Bool, _ backend: String, _ reasonRaw: String, _ protocolVersion: Int) -> Void
    )

    func readChargeGate(
        reply: @escaping (_ ok: Bool, _ inhibited: Bool, _ errorCode: Int32) -> Void
    )

    func setChargeGate(
        inhibited: Bool,
        reply: @escaping (_ ok: Bool, _ verifiedInhibited: Bool, _ errorCode: Int32) -> Void
    )

    func restoreDefaults(
        reply: @escaping (_ ok: Bool, _ errorCode: Int32) -> Void
    )
}
