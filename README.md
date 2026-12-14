<div align="center">

<img src="docs/assets/logo.svg" width="96" height="96" alt="iBattery logo" />

# iBattery

**Smarter charging. Beautifully simple.**

A lightweight, native, open-source battery charge manager for macOS.

[![Platform](https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-000000?style=flat-square&logo=apple)](docs/HARDWARE_RESEARCH.md)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-F05138?style=flat-square&logo=swift&logoColor=white)](iBatteryKit/Package.swift)
[![License: GPL-3.0-only](https://img.shields.io/badge/License-GPL--3.0--only-blue?style=flat-square)](LICENSE)
[![CI](https://github.com/makepado/iBat/actions/workflows/ci.yml/badge.svg)](https://github.com/makepado/iBat/actions/workflows/ci.yml)

**English** | [한국어](README.ko.md) | [日本語](README.ja.md)

</div>

---

## 1. Overview

iBattery is a native macOS menu bar utility designed around three essentials: setting a custom battery charge limit, triggering a one-click Boost to 100%, and running recurring weekly charging schedules.

It has no permanent Dock icon, no telemetry, no analytics, no accounts, and no unnecessary background polling. Every hardware write is verified by read-back before the UI reports a limit as active.

## 2. Features

- **Custom Charge Limit (50%–100%, 5% steps)**
  - Default limit of `80%`, configurable down to `50%` (including `60%`) where supported by verified Apple Silicon SMC control.
  - Strictly distinguishes **Requested Policy** from **Confirmed Hardware Limit** — never displays a limit as applied without read-back confirmation.
  - Gracefully switches to read-only mode with clear diagnostics on unsupported hardware.
- **One-Click Boost to 100%**
  - Temporarily overrides the limit to charge up to `100%`, then automatically and idempotently restores the active schedule or default limit without forcing battery discharge.
  - Survives app restarts, AC unplug/replug cycles, and system sleep/wake.
- **Weekly Charging Schedule**
  - Create multiple recurring rules with selected weekdays, start/end times, midnight-crossing support, and target charge limits.
  - Overlap validation, system time zone & Daylight Saving Time support, and event-driven scheduling via a single coalesced wall-clock timer.

## 3. Screenshots

Real application screenshots will be added to `docs/assets/` after capturing the running menu bar popover and Settings window on physical Apple Silicon macOS hardware.

## 4. Installation

Public signed releases will appear under [GitHub Releases](https://github.com/makepado/iBat/releases) once a tagged release is published.

Until a signed public DMG release is published, build and run from source on macOS using Xcode (see [Build From Source](#7-build-from-source) and [Building & Distribution](docs/BUILD_AND_DISTRIBUTION.md)).

## 5. Compatibility

- **Target Platforms**: Apple Silicon MacBooks (`arm64`) running **macOS 14 Sonoma** or later.
- **Hardware Control Backends**:
  - `CHTE` (4-byte gate — newer Apple Silicon / Sequoia & Tahoe firmware)
  - `CH0B` + `CH0C` (1-byte gates — M1, M2, and early M3 firmware)
- **Read-Only Fallback**:
  - Intel Macs, desktop Macs without a battery, unsigned/ad-hoc builds, and firmware that gates SMC charge keys behind `com.apple.private.iokit.soc-limit` (`kIOReturnNotPrivileged`) run safely in **read-only mode** with clear status messages.
- **macOS 26.4+ Built-in Charge Limit**: Apple's built-in 80–100% limit runs independently. When iBattery's hardware control is disabled or read-only, macOS manages charging normally.

See [Hardware Research & Compatibility](docs/HARDWARE_RESEARCH.md) for full details.

## 6. How It Works

1. **Unprivileged Menu Bar App (`iBattery`)** observes battery telemetry via `IOKit` run-loop notifications (`IOPSNotificationCreateRunLoopSource`) and resolves the active limit through [`ChargePolicyResolver`](iBatteryKit/Sources/iBatteryCore/Policy/ChargePolicyResolver.swift) with strict priority: **Boost > Weekly Schedule > Default Limit**.
2. **Privileged Helper (`iBatteryHelper`)** is registered via `SMAppService.daemon` and accepts XPC requests only from a matching Team-signed `iBattery` app bundle (`setCodeSigningRequirement`).
3. **Verified Enforcement** toggles the SMC charge gate using a 3% hysteresis loop and verifies every write with immediate read-back. Before sleep (when limit `< 100%`), charging is paused to prevent overshoot, and on quit or helper termination, macOS defaults are restored.

See [Architecture](docs/ARCHITECTURE.md) and [Performance](docs/PERFORMANCE.md).

## 7. Build From Source

```bash
git clone https://github.com/makepado/iBat.git
cd iBat

# Run core logic tests & localization verification
swift test --package-path iBatteryKit
python3 scripts/verify-localizations.py

# Build and test macOS app (ad-hoc / unsigned local build)
xcodebuild test \
  -project iBattery.xcodeproj \
  -scheme iBattery \
  -configuration Debug \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="" \
  CODE_SIGN_IDENTITY="-"

# Build Release .app and unsigned development .dmg
bash scripts/build-app.sh
bash scripts/package-dmg.sh
```

> **Note:** Unsigned local builds run in read-only / optional Simulation Preview mode because the privileged helper refuses unauthenticated XPC callers. To test live SMC hardware control locally, select your Apple Developer Team in Xcode for both `iBattery` and `iBatteryHelper`. See [Building & Distribution](docs/BUILD_AND_DISTRIBUTION.md).

## 8. Localization

iBattery ships with complete translations in **English (`en`)**, **Korean (`ko`)**, and **Japanese (`ja`)** using Apple's String Catalog ([`Localizable.xcstrings`](iBattery/Localization/Localizable.xcstrings)) and `LocalizedStringResource`.

All custom views update immediately when switching between **System Default**, **English**, **한국어**, and **日本語** in **Settings → Language**.

## 9. Contributing

Contributions, localization improvements, and hardware compatibility reports are welcome — no Contributor License Agreement (CLA) is required. See [CONTRIBUTING.md](CONTRIBUTING.md) and [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

## 10. Privacy

iBattery works **100% offline**:
- Zero network requests or cloud synchronization
- Zero telemetry, analytics, or crash-reporting SDKs
- Preferences and schedules are stored strictly locally in `UserDefaults`

## 11. Security

The privileged helper accepts only four narrowly scoped boolean/probe XPC methods, rejects unsigned callers, enforces Team code-signing requirements, never executes shell commands, and never modifies unrelated firmware settings. See [SECURITY.md](SECURITY.md) to report vulnerabilities.

## 12. License

Licensed under the **GNU General Public License v3.0 only** (`GPL-3.0-only`). See [LICENSE](LICENSE).

## 13. Acknowledgments

iBattery builds on the research and open documentation shared by the macOS battery utility community:
- [charlie0129/batt](https://github.com/charlie0129/batt) — Apple Silicon SMC key and macOS firmware compatibility research
- [Ednk-1312/BatteryControl](https://github.com/Ednk-1312/BatteryControl) — Swift daemon architecture and XPC verification insights
- [killerk3emstar/OpenDente](https://github.com/killerk3emstar/OpenDente) — `SMAppService` XPC helper patterns and Apple Silicon SMC struct layout notes
