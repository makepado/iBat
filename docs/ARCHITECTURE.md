# iBattery Architecture

iBattery is structured around a clean separation between **hardware-independent policy logic** (`iBatteryKit`), **native macOS UI & services** (`iBattery`), and a **minimal root XPC helper** (`iBatteryHelper`).

```mermaid
flowchart LR
    UI["SwiftUI Views & AppKit StatusBarController"] --> VM["AppViewModel (MVVM)"]
    VM --> Coord["ChargingCoordinator (iBatteryCore)"]
    Coord --> Resolver["ChargePolicyResolver (Pure Function)"]
    Coord --> Boost["BoostStateMachine"]
    Coord --> Sched["WeeklyScheduleEvaluator"]
    Coord --> Store["SettingsStore (UserDefaults + JSON)"]
    Coord --> HW["BatteryHardwareController"]
    HW --> Mac["MacBatteryController"]
    HW --> Mock["MockBatteryController (Simulation)"]
    HW --> RO["UnsupportedBatteryController (Read-Only)"]
    Mac --> Gate["GateEnforcingBatteryController"]
    Gate --> IOKit["IOKitBatteryStatusSource (IOPS RunLoop)"]
    Gate --> XPC["XPCHelperChargeGate (NSXPCConnection)"]
    XPC --> Helper["iBatteryHelper (SMAppService Daemon)"]
    Helper --> SMC["AppleSMC (CHTE / CH0B+CH0C)"]
```

## Module Breakdown

### 1. `iBatteryKit` (`iBatteryCore`)

Depends strictly on `Foundation` and `Dispatch` (zero AppKit/SwiftUI/IOKit imports) so all charging logic builds and runs deterministically in unit tests on both Linux and macOS:

- **`ChargePolicyResolver`**: Pure, side-effect-free resolver implementing strict policy priority:
  1. Engaged **Boost** (`100%`)
  2. Active **Weekly Schedule** rule
  3. **Default Charge Limit** (`50%–100%`, default `80%`)
- **`BoostStateMachine`**: Deterministic lifecycle (`.inactive` → `.starting` → `.active` → `.inactive`).
  - Rejects activation when already full (`>= 100%` or `isFullyCharged`) or when hardware control is unavailable.
  - Never enters `.active` or persists `boostActiveSince` until hardware read-back confirms `100%`.
  - Completion at `100%` is idempotent and restores whatever policy (`schedule` or `defaultLimit`) applies next without discharging.
- **`WeeklyScheduleEvaluator` & `ScheduleValidator`**:
  - Evaluates rules in `Calendar.autoupdatingCurrent` so system time zones and DST spring-forward/fall-back transitions are handled accurately.
  - Supports multiple weekdays and rules crossing midnight (`end < start`).
  - Validates overlaps in timezone-independent week minutes (`0..<10080`).
- **`ChargingCoordinator`**: Serializes all external inputs (battery notifications, scheduled wall-clock transition timer, wake notifications, clock/timezone changes, and user actions). Separates **requested intent** (`policy.requestedLimit`) from **confirmed hardware state** (`HardwareLimitState`).

### 2. `iBattery` (App Process — Unprivileged)

- **AppKit Shell** (`AppDelegate`, `StatusBarController`, `SettingsWindowController`):
  - Runs as `.accessory` (`LSUIElement = true`, no Dock icon).
  - Mounts `PopoverView` inside `NSPopover` lazily on click and tears down `contentViewController` on close to minimize memory and eliminate idle rendering.
- **Service Layer**: `BatteryMonitor`, `BoostManager`, `WeeklyScheduleManager`, `LaunchAtLoginService` (`SMAppService.mainApp`), `HelperInstallationService` (`SMAppService.daemon`), `SystemPowerObserver`, `NotificationManager`, and `DeviceDiagnostics`.
- **Localization**: `LocalizationManager` + `L10n` backed by `Localizable.xcstrings` (`en`, `ko`, `ja`) using `LocalizedStringResource` and locale-aware `Date.FormatStyle`.

### 3. `iBatteryHelper` (Privileged XPC Daemon)

Installed only on explicit user action via `SMAppService.daemon(plistName:)`:

- Exposes four narrowly typed operations in `HelperXPCProtocol`: `probeCapabilities`, `readChargeGate`, `setChargeGate(inhibited:)`, and `restoreDefaults`.
- **Caller Verification**: Inspects its own code signature via `SecCodeCopySelf`. If unsigned/ad-hoc, refuses all XPC connections. When Team-signed, sets `NSXPCConnection.setCodeSigningRequirement` requiring `anchor apple generic`, bundle identifier `io.github.makepado.iBattery`, and matching `certificate leaf[subject.OU]`.
- **Fail-Safe Reset**: Restores default charging (`inhibited = false`) when the XPC client disconnects or on `SIGTERM`/`SIGINT`.
