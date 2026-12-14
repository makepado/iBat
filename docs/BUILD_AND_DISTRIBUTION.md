# Building, Signing, and Distribution

This guide documents how to build `iBattery` locally, package a `.app` bundle and `.dmg` installer, and configure Developer ID signing and Apple notarization for public releases.

## 1. Prerequisites

- macOS 14 Sonoma or newer
- Xcode 15.4 / 16+ (macOS 14.0+ SDK)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (optional if using the committed `iBattery.xcodeproj`; required only after editing `project.yml`)

## 2. Local Development Without an Apple Developer Account

You can clone, build, run unit tests, and launch the UI without a paid Apple Developer Program membership:

```bash
# 1. Run pure core unit tests & localization verification
swift test --package-path iBatteryKit
python3 scripts/verify-localizations.py

# 2. Build and run macOS unit tests with ad-hoc signing
xcodebuild test \
  -project iBattery.xcodeproj \
  -scheme iBattery \
  -configuration Debug \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="" \
  CODE_SIGN_IDENTITY="-"

# 3. Build an unsigned local Release .app and development .dmg
bash scripts/build-app.sh
bash scripts/package-dmg.sh
```

### Important Behavior for Unsigned / Ad-Hoc Builds

By design, `iBatteryHelper` **refuses all XPC connections** when built without an Apple Developer Team code signature (`kSecCodeInfoTeamIdentifier`). On an unsigned build:

- The app launches normally as a menu bar utility.
- Battery status and power source telemetry work via `IOKit`.
- Hardware charge control reports `.unsignedBuild` and remains in **read-only mode**.
- You can toggle **Settings → General → Use Simulation Mode** to test Boost, charge limit changes, and weekly schedules safely in-memory (clearly badged **Simulated**).

To test real SMC hardware writes locally in Xcode, select your personal or organization Apple Developer Team in Xcode's **Signing & Capabilities** for both `iBattery` and `iBatteryHelper` (and ensure `AppViewModel` / `project.yml` bundle IDs match if you customize them).

## 3. Developer ID Signing & Apple Notarization (Public Releases)

Public macOS releases outside the Mac App Store must be signed with a **Developer ID Application** certificate, hardened runtime enabled, and notarized by Apple so Gatekeeper allows users to launch `iBattery.app` without warnings.

### Required Credentials (Environment Variables or GitHub Secrets)

Never commit certificates, passwords, or `.p12` files into the repository.

- `DEVELOPMENT_TEAM` — 10-character Apple Developer Team ID
- `DEVELOPER_ID_APPLICATION` — e.g. `"Developer ID Application: Your Name (TEAMID)"`
- Either:
  - `NOTARYTOOL_KEYCHAIN_PROFILE` — local keychain profile created with `xcrun notarytool store-credentials`
  - Or `APPLE_NOTARY_APPLE_ID` + `APPLE_NOTARY_PASSWORD` (app-specific password) for CI

### Building & Packaging a Signed, Notarized DMG

```bash
export DEVELOPMENT_TEAM="YOURTEAMID"
export DEVELOPER_ID_APPLICATION="Developer ID Application: Your Name (YOURTEAMID)"
export NOTARYTOOL_KEYCHAIN_PROFILE="iBattery-Notary"

bash scripts/build-app.sh
bash scripts/package-dmg.sh
```

What the scripts perform when signing credentials are present:
1. Build `iBattery.app` (arm64 Release) with embedded `Contents/Library/HelperTools/io.github.makepado.iBattery.helper` and `Contents/Library/LaunchDaemons/io.github.makepado.iBattery.helper.plist`.
2. Sign the helper tool first with `--options runtime --timestamp`, then sign `iBattery.app` with `--options runtime --timestamp`, and verify with `codesign --verify --deep --strict`.
3. Create a compressed `UDZO` image `build/iBattery-<version>-macos.dmg` with an `/Applications` drag-and-drop link.
4. Sign the `.dmg`, submit to `xcrun notarytool submit --wait`, staple the notarization ticket via `xcrun stapler staple`, and generate a `.sha256` checksum.

If credentials are absent, `package-dmg.sh` produces `build/iBattery-<version>-unsigned-dev.dmg` and explicitly prints that the image is **not** signed or notarized.

## 4. Gatekeeper Notes

- **Signed + Notarized builds** (`iBattery-<version>-macos.dmg`): Open directly on macOS without Gatekeeper overrides.
- **Unsigned development builds** (`iBattery-<version>-unsigned-dev.dmg`): Intended only for local developer testing. macOS Gatekeeper blocks downloaded unsigned apps by default; developers testing their own local build can inspect attributes rather than distributing unsigned binaries to end users.

## 5. GitHub Actions Workflows

- **CI** ([`.github/workflows/ci.yml`](../.github/workflows/ci.yml)): Runs on every push/PR to `main`:
  - `ubuntu-24.04`: `swift test` in `iBatteryKit` + `python3 scripts/verify-localizations.py`
  - `macos-15`: `xcodegen generate`, `xcodebuild test`, and unsigned development `.app` + `.dmg` build check
- **Release** ([`.github/workflows/release.yml`](../.github/workflows/release.yml)): Triggered on `v*` tags; imports `MACOS_SIGNING_CERTIFICATE_P12_BASE64` into an ephemeral keychain if secrets exist and publishes release artifacts clearly labeled according to their signing state.
