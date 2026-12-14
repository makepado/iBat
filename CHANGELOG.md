# Changelog

All notable changes to iBattery will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- `iBatteryKit` core library with `ChargePolicyResolver`, `BoostStateMachine`, `WeeklyScheduleEvaluator`, `ScheduleValidator`, `GateEnforcingBatteryController`, `MockBatteryController`, `UnsupportedBatteryController`, `ChargingCoordinator`, and `SettingsStore`.
- Native macOS menu bar app (`iBattery`) with lazy `NSPopover` mounting, Settings window, custom charge limit slider (50%–100%, 5% steps), Boost to 100%, weekly recurring schedule editor (including midnight crossing and overlap validation), and optional clearly-badged Simulation Mode.
- Privileged XPC helper (`iBatteryHelper`) with Team code-signing verification, `CHTE` / `CH0B`+`CH0C` SMC charge-gate probing, mandatory read-back verification, and fail-safe restoration on disconnect or termination signals.
- Full localization in English (`en`), Korean (`ko`), and Japanese (`ja`) via `Localizable.xcstrings` and `LocalizedStringResource`, verified by `scripts/verify-localizations.py` and `LocalizationCompletenessTests`.
- XcodeGen project specification (`project.yml`), build/DMG packaging scripts (`scripts/build-app.sh`, `scripts/package-dmg.sh`), GitHub Actions CI/Release workflows, documentation, and community templates under `GPL-3.0-only`.
