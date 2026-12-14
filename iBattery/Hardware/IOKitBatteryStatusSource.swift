// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import IOKit.ps
import iBatteryCore

/// Reads internal battery telemetry from IOKit Power Sources using zero-polling
/// `IOPSNotificationCreateRunLoopSource` run-loop callbacks.
@MainActor
public final class IOKitBatteryStatusSource: BatteryStatusSource {
    private final class ObserverBox: @unchecked Sendable {
        let handler: @MainActor (BatteryStatus) -> Void
        let source: IOKitBatteryStatusSource
        var runLoopSource: CFRunLoopSource?

        init(source: IOKitBatteryStatusSource, handler: @escaping @MainActor (BatteryStatus) -> Void) {
            self.source = source
            self.handler = handler
        }

        @MainActor
        func fire() {
            guard let status = try? source.currentStatus() else { return }
            handler(status)
        }
    }

    public init() {}

    public func currentStatus() throws -> BatteryStatus {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            throw HardwareError.batteryUnavailable
        }

        for item in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, item)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            let type = desc[kIOPSTypeKey as String] as? String
            guard type == kIOPSInternalBatteryType else {
                continue
            }

            let current = desc[kIOPSCurrentCapacityKey as String] as? Int ?? 0
            let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int ?? 100
            let percentage: Int
            if maxCap > 0 {
                percentage = min(max(Int((Double(current) / Double(maxCap) * 100.0).rounded()), 0), 100)
            } else {
                percentage = min(max(current, 0), 100)
            }

            let powerState = desc[kIOPSPowerSourceStateKey as String] as? String
            let isPluggedIn = (powerState == kIOPSACPowerValue)
            let isCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
            let isFullyCharged = (desc[kIOPSIsChargedKey as String] as? Bool) ?? false

            return BatteryStatus(
                percentage: percentage,
                isPluggedIn: isPluggedIn,
                isCharging: isCharging,
                isFullyCharged: isFullyCharged
            )
        }

        throw HardwareError.batteryUnavailable
    }

    public func startObserving(_ handler: @escaping @MainActor (BatteryStatus) -> Void) -> HardwareObservation {
        let box = ObserverBox(source: self, handler: handler)
        let retained = Unmanaged.passRetained(box)

        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            let box = Unmanaged<ObserverBox>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async {
                MainActor.assumeIsolated { box.fire() }
            }
        }

        if let unmanagedSource = IOPSNotificationCreateRunLoopSource(callback, retained.toOpaque()) {
            let rls = unmanagedSource.takeRetainedValue()
            box.runLoopSource = rls
            CFRunLoopAddSource(CFRunLoopGetMain(), rls, .commonModes)
            return HardwareObservation {
                MainActor.assumeIsolated {
                    if let active = box.runLoopSource {
                        CFRunLoopRemoveSource(CFRunLoopGetMain(), active, .commonModes)
                        CFRunLoopSourceInvalidate(active)
                        box.runLoopSource = nil
                    }
                    retained.release()
                }
            }
        } else {
            retained.release()
            return HardwareObservation {}
        }
    }
}
