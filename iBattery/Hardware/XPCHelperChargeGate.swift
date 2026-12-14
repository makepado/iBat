// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import IOKit
import iBatteryCore

/// Communicates with the privileged helper over a narrowly scoped XPC interface.
@MainActor
public final class XPCHelperChargeGate: ChargeGate {
    private var connection: NSXPCConnection?
    private let timeoutSeconds: TimeInterval

    public init(timeoutSeconds: TimeInterval = 5.0) {
        self.timeoutSeconds = timeoutSeconds
    }

    public func invalidate() {
        connection?.invalidate()
        connection = nil
    }

    public func probe() async -> ChargeGateAvailability {
        do {
            return try await callHelper { proxy, finish in
                proxy.probeCapabilities { supported, backend, reasonRaw, version in
                    guard version == HelperConstants.protocolVersion else {
                        finish(.success(.unavailable(.helperUnavailable)))
                        return
                    }
                    if supported {
                        finish(.success(.available(backendIdentifier: backend)))
                    } else {
                        let reason = UnsupportedReason(rawValue: reasonRaw) ?? .unsupportedFirmware
                        finish(.success(.unavailable(reason)))
                    }
                }
            }
        } catch {
            return .unavailable(.helperUnavailable)
        }
    }

    public func read() async throws -> ChargeGateState {
        try await callHelper { proxy, finish in
            proxy.readChargeGate { ok, inhibited, errorCode in
                if ok {
                    finish(.success(inhibited ? .inhibited : .allowed))
                } else if errorCode == Int32(kIOReturnNotPrivileged) {
                    finish(.failure(HardwareError.unsupported(.controlRejected)))
                } else {
                    finish(.failure(HardwareError.readFailed(code: errorCode)))
                }
            }
        }
    }

    public func write(_ state: ChargeGateState) async throws {
        let desiredInhibited = (state == .inhibited)
        let confirmedInhibited: Bool = try await callHelper { proxy, finish in
            proxy.setChargeGate(inhibited: desiredInhibited) { ok, verifiedInhibited, errorCode in
                if ok {
                    finish(.success(verifiedInhibited))
                } else if errorCode == Int32(kIOReturnNotPrivileged) {
                    finish(.failure(HardwareError.unsupported(.controlRejected)))
                } else if errorCode == -1001 {
                    finish(.failure(HardwareError.verificationFailed))
                } else {
                    finish(.failure(HardwareError.writeFailed(code: errorCode)))
                }
            }
        }
        guard confirmedInhibited == desiredInhibited else {
            throw HardwareError.verificationFailed
        }
    }

    public func restoreDefaults() async {
        let _: Bool? = try? await callHelper { proxy, finish in
            proxy.restoreDefaults { ok, errorCode in
                if ok {
                    finish(.success(true))
                } else {
                    finish(.failure(HardwareError.writeFailed(code: errorCode)))
                }
            }
        }
    }

    // MARK: - XPC Plumbing

    private func activeConnection() -> NSXPCConnection {
        if let connection { return connection }
        let conn = NSXPCConnection(machServiceName: HelperConstants.machServiceName, options: .privileged)
        conn.remoteObjectInterface = NSXPCInterface(with: HelperXPCProtocol.self)
        conn.invalidationHandler = { [weak self] in
            Task { @MainActor in
                self?.connection = nil
            }
        }
        conn.resume()
        connection = conn
        return conn
    }

    private func callHelper<T: Sendable>(
        _ invoke: (HelperXPCProtocol, @escaping @Sendable (Result<T, Error>) -> Void) -> Void
    ) async throws -> T {
        let conn = activeConnection()
        let timeout = timeoutSeconds

        return try await withCheckedThrowingContinuation { continuation in
            let state = ContinuationGate<T>(continuation)

            let timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInitiated))
            timer.schedule(deadline: .now() + timeout)
            timer.setEventHandler {
                state.resolve(.failure(HardwareError.timeout))
            }
            timer.resume()

            let finish: @Sendable (Result<T, Error>) -> Void = { result in
                timer.cancel()
                state.resolve(result)
            }

            let proxy = conn.remoteObjectProxyWithErrorHandler { _ in
                finish(.failure(HardwareError.helperUnavailable))
            } as? HelperXPCProtocol

            guard let proxy else {
                finish(.failure(HardwareError.helperUnavailable))
                return
            }

            invoke(proxy, finish)
        }
    }
}

private final class ContinuationGate<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Error>?

    init(_ continuation: CheckedContinuation<T, Error>) {
        self.continuation = continuation
    }

    func resolve(_ result: Result<T, Error>) {
        lock.lock()
        let cont = continuation
        continuation = nil
        lock.unlock()
        cont?.resume(with: result)
    }
}
