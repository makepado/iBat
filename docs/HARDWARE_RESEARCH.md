# Hardware Research & Compatibility Analysis

This document records the technical findings behind iBattery's hardware control design, based on inspecting open-source Apple Silicon battery control projects and Apple platform behavior.

## Reference Projects Examined

| Project | License | Architecture | Primary Control Mechanisms | Maintenance Status (at review) |
|---|---|---|---|---|
| [charlie0129/batt](https://github.com/charlie0129/batt) | **GPL-2.0** | Go daemon + Unix socket + CLI/GUI | SMC keys (`CH0B`/`CH0C`, `CHTE`, `bfF0`/`bfD0`/`bfE0`), `PowerUIAgent` / `pmset` native mode on macOS 27 Beta 4+, adapter cut (`CH0I`/`CHIE`) | Actively maintained (1.9k+ stars) |
| [Ednk-1312/BatteryControl](https://github.com/Ednk-1312/BatteryControl) | **MIT** | SwiftUI app + `BatteryCore` + privileged XPC daemon | SMC runtime probing across M1–M5 / macOS 14–27, read-back verification, explicit read-only fallback | Active open-source Swift implementation |
| [killerk3emstar/OpenDente](https://github.com/killerk3emstar/OpenDente) | **GPL-3.0** | SwiftUI menu bar app + `SMAppService` XPC helper | SMC probing (`CH0B`/`CH0C` and `CHTE`), IOKit telemetry, `NotChargingReason` decoding, read-back checks | Maintained (beta on M4 + macOS 26) |

### License Compatibility Decision

Because `charlie0129/batt` is licensed under **GPL-2.0** (without "or later"), copying Go/C source files from `batt` into a **GPL-3.0-only** codebase would create a license conflict. **No source code from `batt` was copied into iBattery.** iBattery's SMC interface (`iBatteryHelper/AppleSMC.swift`) and policy engine (`iBatteryKit`) are original **GPL-3.0-only** Swift implementations informed by public knowledge of Apple Silicon SMC key layouts.

---

## Apple Silicon Battery Control Findings

### 1. Public Apple APIs Do Not Expose Custom Third-Party Limits Below 80%

- On macOS 14 Sonoma and macOS 15 Sequoia, Apple provides *Optimized Battery Charging*, which learns charging habits automatically without a user-selectable target percentage.
- Starting with **macOS 26.4**, Apple introduced a built-in *Battery Charge Limit* setting in **System Settings → Battery** covering **80%–100%** in 5% increments.
- Apple does **not** provide a public third-party API to write arbitrary charge limits such as **50%–75%** (for example, a 60% daily cap).

### 2. SMC Charge-Gate Keys on Apple Silicon

Reading battery status (percentage, AC connection, charging state) via `IOKit.ps` (`IOPSCopyPowerSourcesInfo`) requires **no elevated privileges**. Controlling charging via `AppleSMC` requires root privileges (which iBattery isolates in `io.github.makepado.iBattery.helper` via `SMAppService.daemon`).

Probed at runtime on `arm64`:

1. **Modern Apple Silicon / Sequoia & Tahoe Firmware (`CHTE`)**:
   - 4-byte (`ui32`) key.
   - `00 00 00 00`: charging allowed.
   - `01 00 00 00`: charging inhibited.
2. **M1 / M2 / Early M3 Firmware (`CH0B` + `CH0C`)**:
   - Pair of 1-byte (`ui8`) keys.
   - `0x00`: charging allowed.
   - `0x02`: charging inhibited.
3. **20xxx / macOS 27 Era Firmware (`bfF0`, `bfD0`, `bfE0`) and Privilege Gating**:
   - On firmware starting around macOS 27 Developer Beta 4 (`20457.0.125.0.2`+), Apple gated SMC charge-control keys behind a private entitlement (`com.apple.private.iokit.soc-limit`), causing `AppleSMC` calls to return `kIOReturnNotPrivileged` even when running as `root`.
   - iBattery treats `kIOReturnNotPrivileged` as `.controlRejected` and switches safely to **read-only mode** rather than attempting entitlement bypasses or forcing wall-power disconnects (`CH0I`/`CHIE`) that can unexpectedly shut down clamshell setups.

### 3. Why Software Hysteresis Is Required

When using binary SMC charge-gate keys (`CHTE` or `CH0B`/`CH0C`), the firmware only knows *allow charging* vs. *inhibit charging* — there is no firmware register for "hold 60%".

`GateEnforcingBatteryController` implements a conservative 3% hysteresis loop:
- At `percentage >= limit` (when `limit < 100`), charging is **inhibited**.
- At `percentage <= limit - 3`, charging is **allowed**.
- Between `limit - 3` and `limit`, the current gate state is preserved to avoid oscillating writes.
- Every write is immediately **read back** twice (inside `AppleSMC.setChargingInhibited` and inside `GateEnforcingBatteryController`) before iBattery ever reports `.confirmed`.
- **No forced discharging**: iBattery never cuts AC power (`CH0I`/`CHIE`) to drain a battery down to a lower limit.

### 4. Sleep / Wake & Reboot Behavior

- Because macOS suspends user-space apps and event callbacks during sleep, binary charge gates cannot dynamically stop charging at 60% if charging was allowed when the Mac went to sleep.
- Before sleep (`NSWorkspace.willSleepNotification`), if the active limit is below 100%, `GateEnforcingBatteryController.prepareForSleep()` inhibits charging so the battery cannot overshoot while sleeping.
- On wake (`NSWorkspace.didWakeNotification`), `ChargingCoordinator.systemDidWake()` clears cached gate assumptions, re-reads battery telemetry, evaluates missed schedule transitions, and reconciles the hardware state.
- On quit (`applicationShouldTerminate`) or helper termination (`SIGTERM`/`SIGINT` / XPC invalidation), iBattery restores the gate to `.allowed` so the Mac is never left unable to charge.

### 5. Coexistence with macOS Native Charge Limit and Other Tools

- On macOS 26.4+, Apple's built-in 80–100% limit acts as an independent firmware gate. When iBattery is turned off, uninstalled, or in read-only mode, macOS continues managing charging normally.
- iBattery refuses to start writes without explicit user opt-in (`hardwareControlEnabled`), Team-signed XPC identity verification, and successful SMC probing.
- Do not run multiple SMC battery-control utilities (such as AlDente, `batt`, OpenDente, or BatteryControl) simultaneously, as competing controllers will overwrite each other's SMC gate state.

### 6. Supported Scope vs. Read-Only Fallback

| Platform / Condition | Mode | Reason Reported |
|---|---|---|
| Apple Silicon MacBook (M1–M4+ family) + signed build + helper enabled + writable `CHTE` or `CH0B`/`CH0C` | **Read / Write** (50–100%, 5% steps) | Verified by SMC read-back |
| Apple Silicon MacBook with `kIOReturnNotPrivileged` (`soc-limit` gated firmware) | **Read-Only** | `controlRejected` |
| Apple Silicon MacBook without known charge-gate keys | **Read-Only** | `unsupportedFirmware` |
| Intel Mac (`x86_64`) | **Read-Only** | `notAppleSilicon` |
| Unsigned / ad-hoc local build | **Read-Only** (plus optional Simulation Preview) | `unsignedBuild` |
| Desktop Mac (Mac mini, Mac Studio, iMac, Mac Pro) | **Read-Only** | `noBattery` |
