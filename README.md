<div align="center">

<img src="docs/assets/logo.svg" width="88" height="88" alt="iBattery logo" />

# iBattery

**Charge smarter. Stay out of the way.**

A native, lightweight macOS menu bar utility for Apple Silicon battery charge limits.

[![Platform](https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-000000?style=flat-square&logo=apple)](docs/HARDWARE_RESEARCH.md)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-F05138?style=flat-square&logo=swift&logoColor=white)](iBatteryKit/Package.swift)
[![License: GPL-3.0-only](https://img.shields.io/badge/License-GPL--3.0--only-blue?style=flat-square)](LICENSE)
[![CI](https://github.com/makepado/iBat/actions/workflows/ci.yml/badge.svg)](https://github.com/makepado/iBat/actions/workflows/ci.yml)

**English** · [한국어](README.ko.md) · [日本語](README.ja.md)

</div>

---

iBattery keeps your MacBook battery at a healthy charge limit without cluttering your menu bar or running background telemetry. Set your target limit once, boost to 100% when you need a full day unplugged, or let weekly schedules handle the routine automatically.

## Why iBattery

- **Native & Quiet** — Lives solely in the menu bar as a compact circular ring gauge, mounts its popover lazily on click, and uses zero background UI rendering when closed.
- **Verified Hardware Control** — Every SMC charge-gate write is immediately read back and verified before the app reports a limit as applied.
- **100% Private & Open Source** — Runs completely offline with no accounts, no analytics, no network calls, and GPL-3.0-only source code.

## Features

### Compact Menu Bar Ring & Clean Popover
- Displays battery percentage and charging/boost state inside a compact `18×18` circular ring icon (monochrome when idle, green while charging, orange during Boost).
- Offers one-tap **60% / 80% / 100%** preset chips alongside a **50%–100%** (5% step) slider.
- Falls back cleanly to **read-only mode** with clear diagnostics on unsupported hardware or unsigned builds.

### One-Click Boost to 100%
- Temporarily raises the limit to `100%` when you need maximum runtime, then automatically restores your active schedule or default limit once full — without forcing battery discharge.
- Persists reliably across app restarts, AC unplug/replug cycles, and sleep/wake.

### Weekly Charging Schedules
- Create recurring rules by weekday and time window, including midnight-crossing schedules (`22:00–06:00`).
- Automatically validates overlapping rules, respects system time zone and Daylight Saving Time changes, and runs via a single coalesced wall-clock timer.

## Compatibility

| Category | Details |
| :--- | :--- |
| **Target Platform** | Apple Silicon MacBooks (`arm64`) running **macOS 14 Sonoma** or later |
| **SMC Backends** | `CHTE` (4-byte gate on newer Apple Silicon / Sequoia & Tahoe) · `CH0B` + `CH0C` (1-byte gates on M1, M2, and early M3) |
| **Read-Only Fallback** | Intel Macs, desktop Macs without a battery, unsigned/ad-hoc builds, and `kIOReturnNotPrivileged` firmware run safely in read-only mode |
| **macOS 26.4+ Coexistence** | Apple's built-in 80–100% charge limit runs normally whenever iBattery is in read-only mode |

See [Hardware Research & Compatibility](docs/HARDWARE_RESEARCH.md) for firmware-level details.

## How It Works

1. **Menu Bar App (`iBattery`)** listens to `IOKit` power notifications (`IOPSNotificationCreateRunLoopSource`) and resolves the active target via [`ChargePolicyResolver`](iBatteryKit/Sources/iBatteryCore/Policy/ChargePolicyResolver.swift) with strict priority: **Boost > Weekly Schedule > Default Limit**.
2. **Privileged Helper (`iBatteryHelper`)** registers through `SMAppService.daemon` and accepts XPC requests only from a matching Apple Developer Team-signed `iBattery` app bundle (`setCodeSigningRequirement`).
3. **Verified Enforcement** applies a 3% hysteresis loop to the SMC charge gate and confirms every write with read-back. Before sleep (when limit `< 100%`), charging is paused to prevent overshoot; on quit or helper exit, macOS defaults are restored.

See [Architecture](docs/ARCHITECTURE.md) and [Performance](docs/PERFORMANCE.md) for more.

## Installation & Build From Source

Signed DMG builds will be published on [GitHub Releases](https://github.com/makepado/iBat/releases). Until then, you can build and run iBattery directly from Xcode:

```bash
git clone https://github.com/makepado/iBat.git
cd iBat

# Run core unit tests & localization checks
swift test --package-path iBatteryKit
python3 scripts/verify-localizations.py

# Build and test macOS app (unsigned local build)
xcodebuild test \
  -project iBattery.xcodeproj \
  -scheme iBattery \
  -configuration Debug \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="" \
  CODE_SIGN_IDENTITY="-"

# Build Release .app and local .dmg
bash scripts/build-app.sh
bash scripts/package-dmg.sh
```

> **Note:** Unsigned local builds run in **read-only mode** because the privileged helper rejects unauthenticated XPC callers for security. To test live SMC hardware control locally, select your Apple Developer Team in Xcode for both `iBattery` and `iBatteryHelper`. See [Building & Distribution](docs/BUILD_AND_DISTRIBUTION.md).

## Localization

Complete translations in **English (`en`)**, **한국어 (`ko`)**, and **日本語 (`ja`)** powered by Apple's String Catalog ([`Localizable.xcstrings`](iBattery/Localization/Localizable.xcstrings)) and `LocalizedStringResource`. Switch anytime under **Settings → Language** with instant UI updates.

## Privacy & Security

- **100% Offline**: Zero network requests, zero cloud sync, zero telemetry or analytics SDKs. All preferences and schedules stay locally in `UserDefaults`.
- **Minimal Privilege**: `iBatteryHelper` exposes only four narrowly scoped probe/gate XPC methods, verifies the caller's Team signature, never executes shell commands, and never touches unrelated firmware settings. See [SECURITY.md](SECURITY.md) to report vulnerabilities.

## Contributing & License

Contributions, translations, and hardware compatibility reports are welcome — no CLA required. See [CONTRIBUTING.md](CONTRIBUTING.md) and [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

Licensed under **GNU General Public License v3.0 only** (`GPL-3.0-only`). See [LICENSE](LICENSE).

## Acknowledgments

Built upon the research and open documentation shared by the macOS battery utility community:

- [charlie0129/batt](https://github.com/charlie0129/batt) — Apple Silicon SMC keys and firmware compatibility research
- [Ednk-1312/BatteryControl](https://github.com/Ednk-1312/BatteryControl) — Swift daemon architecture and XPC verification insights
- [killerk3emstar/OpenDente](https://github.com/killerk3emstar/OpenDente) — `SMAppService` XPC helper patterns and Apple Silicon SMC struct notes
