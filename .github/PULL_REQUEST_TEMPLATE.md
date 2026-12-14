## Summary

<!-- Briefly describe what this pull request changes and why. -->

## Verification Checklist

- [ ] `swift test --package-path iBatteryKit` passes with zero warnings
- [ ] `python3 scripts/verify-localizations.py` passes (all new/changed strings translated in `en`, `ko`, and `ja`)
- [ ] On macOS: `xcodebuild test -project iBattery.xcodeproj -scheme iBattery` passes
- [ ] No private identifiers, secrets, certificates, or incompatible `GPL-2.0`-only code introduced
- [ ] `SPDX-License-Identifier: GPL-3.0-only` header included on any new Swift source files
