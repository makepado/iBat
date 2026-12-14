#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Builds iBattery.app cleanly in Release mode.
#
# Without signing credentials, produces an ad-hoc/unsigned local development
# build (read-only + simulation preview; privileged helper refuses unsigned callers).
# With DEVELOPER_ID_APPLICATION and DEVELOPMENT_TEAM set, signs the helper and
# app bundle with Hardened Runtime and secure timestamps.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-${ROOT_DIR}/build}"
DERIVED_DATA="${DERIVED_DATA:-${BUILD_DIR}/DerivedData}"
CONFIG="${CONFIGURATION:-Release}"
ARCHS="${ARCHS:-arm64}"

DEVELOPER_ID="${DEVELOPER_ID_APPLICATION:-}"
TEAM_ID="${DEVELOPMENT_TEAM:-}"

if command -v xcodegen >/dev/null 2>&1; then
  echo "==> Regenerating Xcode project via XcodeGen"
  (cd "${ROOT_DIR}" && xcodegen generate)
fi

rm -rf "${BUILD_DIR}/export"
mkdir -p "${BUILD_DIR}/export"

XCODEBUILD_ARGS=(
  -project "${ROOT_DIR}/iBattery.xcodeproj"
  -scheme iBattery
  -configuration "${CONFIG}"
  -derivedDataPath "${DERIVED_DATA}"
  ARCHS="${ARCHS}"
  ONLY_ACTIVE_ARCH=NO
)

if [[ -n "${DEVELOPER_ID}" && -n "${TEAM_ID}" ]]; then
  echo "==> Building signed Release app for Team ${TEAM_ID}"
  XCODEBUILD_ARGS+=(
    CODE_SIGN_STYLE=Manual
    DEVELOPMENT_TEAM="${TEAM_ID}"
    CODE_SIGN_IDENTITY="${DEVELOPER_ID}"
  )
else
  echo "==> Building unsigned/ad-hoc development build (no Apple Developer credentials supplied)"
  XCODEBUILD_ARGS+=(
    CODE_SIGN_STYLE=Manual
    DEVELOPMENT_TEAM=""
    CODE_SIGN_IDENTITY="-"
  )
fi

xcodebuild "${XCODEBUILD_ARGS[@]}" build

APP_SRC="${DERIVED_DATA}/Build/Products/${CONFIG}/iBattery.app"
APP_DST="${BUILD_DIR}/export/iBattery.app"
rm -rf "${APP_DST}"
ditto "${APP_SRC}" "${APP_DST}"

HELPER_BIN="${APP_DST}/Contents/Library/HelperTools/io.github.makepado.iBattery.helper"

if [[ -n "${DEVELOPER_ID}" && -n "${TEAM_ID}" ]]; then
  echo "==> Signing embedded helper and app bundle with Developer ID"
  codesign --force --options runtime --timestamp \
    --entitlements "${ROOT_DIR}/iBatteryHelper/iBatteryHelper.entitlements" \
    --sign "${DEVELOPER_ID}" "${HELPER_BIN}"

  codesign --force --options runtime --timestamp \
    --entitlements "${ROOT_DIR}/iBattery/Resources/iBattery.entitlements" \
    --sign "${DEVELOPER_ID}" "${APP_DST}"

  codesign --verify --deep --strict --verbose=2 "${APP_DST}"
else
  echo "==> Verifying ad-hoc bundle structure (not Developer ID signed or notarized)"
  codesign --force --sign "-" "${HELPER_BIN}"
  codesign --force --sign "-" "${APP_DST}"
fi

echo "==> Built: ${APP_DST}"
