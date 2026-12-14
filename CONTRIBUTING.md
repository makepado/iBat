# Contributing to iBattery

Thank you for helping improve iBattery! Contributions are accepted under the project's **GPL-3.0-only** license without requiring a Contributor License Agreement (CLA).

## Development Environment

- **Core logic (`iBatteryKit`)**: Builds and runs on macOS 14+ and Linux (Swift 5.10+).
- **macOS Application & Helper (`iBattery`, `iBatteryHelper`)**: Requires macOS 14+ and Xcode 15.4+.

## Getting Started

1. Fork and clone the repository:
   ```bash
   git clone https://github.com/makepado/iBat.git
   cd iBat
   ```
2. Run core logic tests:
   ```bash
   swift test --package-path iBatteryKit
   ```
3. Verify localization completeness (`en`, `ko`, `ja`):
   ```bash
   python3 scripts/verify-localizations.py
   ```
4. On macOS, run the full Xcode test suite:
   ```bash
   xcodebuild test \
     -project iBattery.xcodeproj \
     -scheme iBattery \
     -configuration Debug \
     CODE_SIGN_STYLE=Manual \
     DEVELOPMENT_TEAM="" \
     CODE_SIGN_IDENTITY="-"
   ```

## Regenerating `iBattery.xcodeproj`

If you add, rename, or move source files, update [`project.yml`](project.yml) and run:

```bash
xcodegen generate
```

Do not hand-edit `iBattery.xcodeproj/project.pbxproj` when changes belong in `project.yml`.

## Adding or Updating Translations

iBattery supports **English (`en`)**, **Korean (`ko`)**, and **Japanese (`ja`)** via [`iBattery/Localization/Localizable.xcstrings`](iBattery/Localization/Localizable.xcstrings).

- Keep English (`en`) as `sourceLanguage`.
- Add translations for all three languages (`en`, `ko`, `ja`) with `"state": "translated"`.
- Ensure printf-style format specifiers (`%lld`, `%d`, `%@`, `%1$@`) match across all locales.
- Run `python3 scripts/verify-localizations.py` before opening a pull request.

## Reporting Hardware Compatibility

Use the **Hardware Compatibility Report** issue template and run:

```bash
system_profiler SPHardwareDataType | grep -E "Model Identifier|Chip|System Firmware"
sw_vers
```

Never share serial numbers, hardware UUIDs, or provisioning UUIDs in issue reports.

## Pull Request Guidelines

- Keep changes small, focused, and well-tested.
- Add `// SPDX-License-Identifier: GPL-3.0-only` headers to new original Swift source files.
- Never copy code from `GPL-2.0`-only repositories into this `GPL-3.0-only` codebase.
- Never commit certificates, provisioning profiles, or signing secrets.
- Verify `swift test --package-path iBatteryKit` and `python3 scripts/verify-localizations.py` pass locally.
