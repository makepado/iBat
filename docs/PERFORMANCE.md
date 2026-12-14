# Performance & Energy Efficiency

iBattery is designed to run continuously in the macOS menu bar with minimal CPU, memory, and battery impact.

## Architectural Choices for Low Overhead

1. **Event-Driven Battery Observation (Zero Polling)**
   - [`IOKitBatteryStatusSource`](../iBattery/Hardware/IOKitBatteryStatusSource.swift) registers a single `IOPSNotificationCreateRunLoopSource` on the main run loop rather than polling `pmset` or IOKit on a timer.
2. **Single Coalesced Wall-Clock Timer for Schedules**
   - [`WallClockTimerScheduler`](../iBatteryKit/Sources/iBatteryCore/Scheduling/Clock.swift) arms at most **one** one-shot `DispatchSourceTimer` (`wallDeadline`) set to the next schedule boundary (`nextTransition`), with a 1-second leeway for OS wakeup coalescing. When no weekly rules are active, zero timers are armed.
3. **Zero Background SwiftUI Rendering**
   - [`StatusBarController`](../iBattery/App/StatusBarController.swift) allocates `NSHostingController(rootView: PopoverView(...))` only when the user clicks the menu bar icon and releases `popover.contentViewController = nil` in `popoverDidClose(_:)`. While the popover and Settings window are closed, zero SwiftUI views exist in memory.
4. **Write-on-Change SMC Control**
   - [`ChargingCoordinator`](../iBatteryKit/Sources/iBatteryCore/Policy/ChargingCoordinator.swift) skips hardware calls unless `targetLimit` changes from the confirmed limit or an explicit reconciliation is required (startup, wake, user retry).
   - [`GateEnforcingBatteryController`](../iBatteryKit/Sources/iBatteryCore/Hardware/GateEnforcingBatteryController.swift) maintains a 3% hysteresis band so battery readings near the limit do not cause repeated XPC/SMC round trips.

## Instruments Verification Procedure (On macOS Hardware)

Because development here occurred on Linux without Apple Silicon hardware, live runtime profiling has **not** yet been recorded. Before tagging a public `v1.0` release on a physical MacBook, run the following checks with **Xcode Instruments** on a Release build (`scripts/build-app.sh`):

1. **CPU & Idle Wakeups (`Time Profiler` + `System Trace`)**
   - Launch `iBattery.app`, keep the popover closed for 5 minutes while plugged in and while discharging.
   - Confirm near-0% idle CPU and zero periodic 1–2s polling wakeups in `System Trace`.
2. **Memory & Leaks (`Allocations` + `Leaks`)**
   - Open and close the menu bar popover 20 times, open and close Settings (including the Schedule Editor sheet), and switch languages (`en` → `ko` → `ja` → `System`).
   - Confirm resident memory stabilizes after closing the popover (`popoverDidClose` releases `NSHostingController`) and `Leaks` reports 0 leaked cycles.
3. **Energy Impact (`Activity Monitor → Energy` & `Instruments → Energy Log`)**
   - Leave `iBattery` running across a sleep/wake cycle and a scheduled transition.
   - Verify Energy Impact remains `Low` / negligible.
4. **Sleep / Wake & Error Recovery Manual Matrix**
   - Verify pre-sleep charge inhibition (`limit < 100%`), post-wake state reconciliation, AC unplug/replug during active Boost, and safe fallback when the helper is disabled in System Settings.
