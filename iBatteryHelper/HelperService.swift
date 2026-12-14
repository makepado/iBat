// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import IOKit
import os.log
import Security

/// Privileged XPC service enforcing code-signing validation and strictly scoped
/// SMC battery charge-gate operations.
final class HelperService: NSObject, NSXPCListenerDelegate, HelperXPCProtocol, @unchecked Sendable {
    private let logger = Logger(subsystem: HelperConstants.machServiceName, category: "HelperService")
    private let smc = AppleSMC()
    private let lock = NSLock()
    private let selfTeamID: String? = HelperService.readOwnTeamIdentifier()

    // MARK: - NSXPCListenerDelegate

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        // Never expose an unauthenticated privileged helper from an unsigned/ad-hoc build.
        guard let teamID = selfTeamID, !teamID.isEmpty else {
            logger.error("Refusing XPC connection from pid \(newConnection.processIdentifier, privacy: .public): helper lacks a Developer team signature")
            return false
        }

        let requirement = "anchor apple generic and identifier \"\(HelperConstants.appBundleID)\" and certificate leaf[subject.OU] = \"\(teamID)\""
        newConnection.setCodeSigningRequirement(requirement)
        newConnection.exportedInterface = NSXPCInterface(with: HelperXPCProtocol.self)
        newConnection.exportedObject = self
        newConnection.invalidationHandler = { [weak self] in
            self?.logger.info("XPC client disconnected; restoring system default charge gate")
            _ = self?.restoreDefaultsSync()
        }
        newConnection.resume()
        logger.info("Accepted XPC connection from pid \(newConnection.processIdentifier, privacy: .public)")
        return true
    }

    // MARK: - HelperXPCProtocol

    func probeCapabilities(reply: @escaping (Bool, String, String, Int) -> Void) {
        lock.lock()
        defer { lock.unlock() }

        do {
            let backend = try smc.probeBackend()
            reply(true, backend.rawValue, "", HelperConstants.protocolVersion)
        } catch AppleSMCError.unsupportedArchitecture {
            reply(false, "", "notAppleSilicon", HelperConstants.protocolVersion)
        } catch AppleSMCError.privilegedAccessDenied {
            reply(false, "", "controlRejected", HelperConstants.protocolVersion)
        } catch {
            reply(false, "", "unsupportedFirmware", HelperConstants.protocolVersion)
        }
    }

    func readChargeGate(reply: @escaping (Bool, Bool, Int32) -> Void) {
        lock.lock()
        defer { lock.unlock() }

        do {
            let inhibited = try smc.readChargingInhibited()
            reply(true, inhibited, 0)
        } catch {
            reply(false, false, Self.errorCode(for: error))
        }
    }

    func setChargeGate(inhibited: Bool, reply: @escaping (Bool, Bool, Int32) -> Void) {
        lock.lock()
        defer { lock.unlock() }

        do {
            let confirmed = try smc.setChargingInhibited(inhibited)
            reply(true, confirmed, 0)
        } catch {
            logger.error("setChargeGate(\(inhibited, privacy: .public)) failed: \(String(describing: error), privacy: .public)")
            reply(false, false, Self.errorCode(for: error))
        }
    }

    func restoreDefaults(reply: @escaping (Bool, Int32) -> Void) {
        let code = restoreDefaultsSync()
        reply(code == 0, code)
    }

    @discardableResult
    func restoreDefaultsSync() -> Int32 {
        lock.lock()
        defer { lock.unlock() }

        do {
            _ = try smc.setChargingInhibited(false)
            return 0
        } catch AppleSMCError.unsupportedArchitecture, AppleSMCError.unsupportedFirmware, AppleSMCError.serviceUnavailable {
            return 0
        } catch {
            return Self.errorCode(for: error)
        }
    }

    // MARK: - Helpers

    private static func errorCode(for error: Error) -> Int32 {
        switch error {
        case AppleSMCError.privilegedAccessDenied:
            return Int32(kIOReturnNotPrivileged)
        case let AppleSMCError.openFailed(kr):
            return kr
        case let AppleSMCError.smcCallFailed(kr, smcResult):
            return kr != kIOReturnSuccess ? kr : Int32(smcResult)
        case AppleSMCError.verificationFailed:
            return -1001
        default:
            return -1
        }
    }

    private static func readOwnTeamIdentifier() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let selfCode = code else {
            return nil
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(selfCode, [], &staticCode) == errSecSuccess, let sCode = staticCode else {
            return nil
        }
        var infoCF: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(sCode, flags, &infoCF) == errSecSuccess,
              let info = infoCF as? [String: Any] else {
            return nil
        }
        return info[kSecCodeInfoTeamIdentifier as String] as? String
    }
}
