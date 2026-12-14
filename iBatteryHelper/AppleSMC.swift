// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import IOKit

/// Charge-control key family discovered on the current Apple Silicon Mac.
enum SMCChargeBackend: String {
    /// 4-byte charging gate (`CHTE`), used on newer Apple Silicon / Sequoia+ firmware.
    case chte = "smc.chte"
    /// 1-byte charging gates (`CH0B` + `CH0C`), used on M1/M2/M3 firmware.
    case ch0bc = "smc.ch0b_ch0c"
}

enum AppleSMCError: Error {
    case unsupportedArchitecture
    case serviceUnavailable
    case openFailed(kern_return_t)
    case privilegedAccessDenied
    case smcCallFailed(kern_return_t, smcResult: UInt8)
    case unsupportedFirmware
    case unexpectedKeySize(String, expected: UInt32, actual: UInt32)
    case verificationFailed
}

/// Fixed 80-byte raw buffer matching AppleSMC's `SMCParamStruct` kernel layout.
///
/// Storing into explicit byte offsets guarantees identical ABI layout across
/// Swift compiler versions without relying on Swift struct member padding.
struct SMCParameterBuffer {
    static let byteCount = 80

    private var storage = [UInt8](repeating: 0, count: byteCount)

    mutating func withMutableBytes<R>(_ body: (UnsafeMutableRawPointer) -> R) -> R {
        storage.withUnsafeMutableBytes { ptr in
            body(ptr.baseAddress!)
        }
    }

    func withBytes<R>(_ body: (UnsafeRawPointer) -> R) -> R {
        storage.withUnsafeBytes { ptr in
            body(ptr.baseAddress!)
        }
    }

    var key: UInt32 {
        get { readUInt32(at: 0) }
        set { writeUInt32(newValue, at: 0) }
    }

    var dataSize: UInt32 {
        get { readUInt32(at: 28) }
        set { writeUInt32(newValue, at: 28) }
    }

    var dataType: UInt32 {
        get { readUInt32(at: 32) }
        set { writeUInt32(newValue, at: 32) }
    }

    var result: UInt8 {
        get { storage[40] }
        set { storage[40] = newValue }
    }

    var selector: UInt8 {
        get { storage[42] }
        set { storage[42] = newValue }
    }

    var payload: [UInt8] {
        get { Array(storage[48..<80]) }
        set {
            for i in 0..<32 {
                storage[48 + i] = i < newValue.count ? newValue[i] : 0
            }
        }
    }

    private func readUInt32(at offset: Int) -> UInt32 {
        storage.withUnsafeBytes { ptr in
            ptr.load(fromByteOffset: offset, as: UInt32.self)
        }
    }

    private mutating func writeUInt32(_ value: UInt32, at offset: Int) {
        storage.withUnsafeMutableBytes { ptr in
            ptr.storeBytes(of: value, toByteOffset: offset, as: UInt32.self)
        }
    }
}

/// Minimal IOKit wrapper over `AppleSMC` restricted solely to verified
/// battery charge-gate keys (`CHTE` or `CH0B`/`CH0C`).
final class AppleSMC {
    private static let kKernelIndexSMC: UInt32 = 2
    private static let kSMCReadKey: UInt8 = 5
    private static let kSMCWriteKey: UInt8 = 6
    private static let kSMCGetKeyInfo: UInt8 = 9
    private static let kSMCResultSuccess: UInt8 = 0

    private var connection: io_connect_t = 0
    private(set) var detectedBackend: SMCChargeBackend?

    deinit {
        close()
    }

    func open() throws {
        #if !arch(arm64)
        throw AppleSMCError.unsupportedArchitecture
        #else
        if connection != 0 { return }
        guard let matching = IOServiceMatching("AppleSMC") else {
            throw AppleSMCError.serviceUnavailable
        }
        let service = IOServiceGetMatchingService(mach_port_t(MACH_PORT_NULL), matching)
        guard service != 0 else {
            throw AppleSMCError.serviceUnavailable
        }
        defer { IOObjectRelease(service) }

        var conn: io_connect_t = 0
        let status = IOServiceOpen(service, mach_task_self_, 0, &conn)
        guard status == kIOReturnSuccess else {
            throw AppleSMCError.openFailed(status)
        }
        connection = conn
        #endif
    }

    func close() {
        if connection != 0 {
            IOServiceClose(connection)
            connection = 0
        }
    }

    func probeBackend() throws -> SMCChargeBackend {
        #if !arch(arm64)
        throw AppleSMCError.unsupportedArchitecture
        #else
        try open()

        if let chteSize = try? keyDataSize("CHTE"), chteSize == 4 {
            _ = try readBytes("CHTE", size: 4)
            detectedBackend = .chte
            return .chte
        }

        if let ch0bSize = try? keyDataSize("CH0B"), ch0bSize == 1,
           let ch0cSize = try? keyDataSize("CH0C"), ch0cSize == 1 {
            _ = try readBytes("CH0B", size: 1)
            _ = try readBytes("CH0C", size: 1)
            detectedBackend = .ch0bc
            return .ch0bc
        }

        detectedBackend = nil
        throw AppleSMCError.unsupportedFirmware
        #endif
    }

    func readChargingInhibited() throws -> Bool {
        let backend = try detectedBackend ?? probeBackend()
        switch backend {
        case .chte:
            let bytes = try readBytes("CHTE", size: 4)
            return bytes == [0x01, 0x00, 0x00, 0x00]
        case .ch0bc:
            let b = try readBytes("CH0B", size: 1)
            let c = try readBytes("CH0C", size: 1)
            return b[0] != 0x00 || c[0] != 0x00
        }
    }

    func setChargingInhibited(_ inhibited: Bool) throws -> Bool {
        let backend = try detectedBackend ?? probeBackend()
        switch backend {
        case .chte:
            let bytes: [UInt8] = inhibited ? [0x01, 0x00, 0x00, 0x00] : [0x00, 0x00, 0x00, 0x00]
            try writeBytes("CHTE", bytes: bytes)
        case .ch0bc:
            let byte: UInt8 = inhibited ? 0x02 : 0x00
            try writeBytes("CH0B", bytes: [byte])
            try writeBytes("CH0C", bytes: [byte])
        }

        let confirmed = try readChargingInhibited()
        guard confirmed == inhibited else {
            throw AppleSMCError.verificationFailed
        }
        return confirmed
    }

    // MARK: - Low-level IOKit SMC calls

    private func keyDataSize(_ key: String) throws -> UInt32 {
        var input = SMCParameterBuffer()
        input.key = try fourCC(key)
        input.selector = Self.kSMCGetKeyInfo
        let output = try callSMC(input)
        return output.dataSize
    }

    private func readBytes(_ key: String, size expectedSize: UInt32) throws -> [UInt8] {
        let actualSize = try keyDataSize(key)
        guard actualSize == expectedSize else {
            throw AppleSMCError.unexpectedKeySize(key, expected: expectedSize, actual: actualSize)
        }
        var input = SMCParameterBuffer()
        input.key = try fourCC(key)
        input.dataSize = actualSize
        input.selector = Self.kSMCReadKey
        let output = try callSMC(input)
        return Array(output.payload.prefix(Int(actualSize)))
    }

    private func writeBytes(_ key: String, bytes: [UInt8]) throws {
        let actualSize = try keyDataSize(key)
        guard actualSize == UInt32(bytes.count) else {
            throw AppleSMCError.unexpectedKeySize(key, expected: UInt32(bytes.count), actual: actualSize)
        }
        var input = SMCParameterBuffer()
        input.key = try fourCC(key)
        input.dataSize = actualSize
        input.selector = Self.kSMCWriteKey
        input.payload = bytes
        _ = try callSMC(input)
    }

    private func callSMC(_ input: SMCParameterBuffer) throws -> SMCParameterBuffer {
        var inputBuffer = input
        var outputBuffer = SMCParameterBuffer()
        var outputSize = SMCParameterBuffer.byteCount

        let kr = inputBuffer.withMutableBytes { inPtr in
            outputBuffer.withMutableBytes { outPtr in
                IOConnectCallStructMethod(
                    connection,
                    Self.kKernelIndexSMC,
                    inPtr,
                    SMCParameterBuffer.byteCount,
                    outPtr,
                    &outputSize
                )
            }
        }

        if kr == kIOReturnNotPrivileged {
            throw AppleSMCError.privilegedAccessDenied
        }
        guard kr == kIOReturnSuccess else {
            throw AppleSMCError.smcCallFailed(kr, smcResult: outputBuffer.result)
        }
        guard outputBuffer.result == Self.kSMCResultSuccess else {
            throw AppleSMCError.smcCallFailed(kr, smcResult: outputBuffer.result)
        }
        return outputBuffer
    }

    private func fourCC(_ key: String) throws -> UInt32 {
        let utf8 = Array(key.utf8)
        guard utf8.count == 4 else {
            throw AppleSMCError.unsupportedFirmware
        }
        return (UInt32(utf8[0]) << 24)
            | (UInt32(utf8[1]) << 16)
            | (UInt32(utf8[2]) << 8)
            | UInt32(utf8[3])
    }
}
