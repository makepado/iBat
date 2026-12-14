#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Packages build/export/iBattery.app into a compressed .dmg image and,
# when Apple notarization credentials are provided, notarizes and staples it.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-${ROOT_DIR}/build}"
APP_PATH="${APP_PATH:-${BUILD_DIR}/export/iBattery.app}"

if [[ ! -d "${APP_PATH}" ]]; then
  echo "ERROR: App bundle not found at ${APP_PATH}. Run scripts/build-app.sh first." >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${APP_PATH}/Contents/Info.plist")"
STAGE_DIR="${BUILD_DIR}/dmg-staging"
rm -rf "${STAGE_DIR}"
mkdir -p "${STAGE_DIR}"

ditto "${APP_PATH}" "${STAGE_DIR}/iBattery.app"
ln -s /Applications "${STAGE_DIR}/Applications"

DEVELOPER_ID="${DEVELOPER_ID_APPLICATION:-}"
NOTARY_PROFILE="${NOTARYTOOL_KEYCHAIN_PROFILE:-}"
APPLE_ID="${APPLE_NOTARY_APPLE_ID:-}"
TEAM_ID="${DEVELOPMENT_TEAM:-}"
APP_PASSWORD="${APPLE_NOTARY_PASSWORD:-}"

IS_SIGNED=0
if [[ -n "${DEVELOPER_ID}" && -n "${TEAM_ID}" ]]; then
  IS_SIGNED=1
fi

if [[ "${IS_SIGNED}" -eq 1 ]]; then
  DMG_NAME="iBattery-${VERSION}-macos.dmg"
else
  DMG_NAME="iBattery-${VERSION}-unsigned-dev.dmg"
fi

DMG_PATH="${BUILD_DIR}/${DMG_NAME}"
rm -f "${DMG_PATH}"

echo "==> Creating compressed disk image: ${DMG_PATH}"
hdiutil create \
  -volname "iBattery" \
  -srcfolder "${STAGE_DIR}" \
  -ov \
  -format UDZO \
  "${DMG_PATH}"

rm -rf "${STAGE_DIR}"

if [[ "${IS_SIGNED}" -eq 1 ]]; then
  echo "==> Signing DMG with Developer ID"
  codesign --force --timestamp --sign "${DEVELOPER_ID}" "${DMG_PATH}"

  if [[ -n "${NOTARY_PROFILE}" ]]; then
    echo "==> Submitting DMG for Apple notarization (keychain profile)"
    xcrun notarytool submit "${DMG_PATH}" --keychain-profile "${NOTARY_PROFILE}" --wait
    xcrun stapler staple "${DMG_PATH}"
    xcrun stapler validate "${DMG_PATH}"
  elif [[ -n "${APPLE_ID}" && -n "${APP_PASSWORD}" ]]; then
    echo "==> Submitting DMG for Apple notarization"
    xcrun notarytool submit "${DMG_PATH}" \
      --apple-id "${APPLE_ID}" \
      --team-id "${TEAM_ID}" \
      --password "${APP_PASSWORD}" \
      --wait
    xcrun stapler staple "${DMG_PATH}"
    xcrun stapler validate "${DMG_PATH}"
  else
    echo "==> NOTE: Signed with Developer ID, but no notarization credentials provided; Gatekeeper notarization was NOT run."
  fi
else
  echo "==> NOTE: Created unsigned development DMG (${DMG_NAME}). Not signed or notarized."
fi

shasum -a 256 "${DMG_PATH}" > "${DMG_PATH}.sha256"
echo "==> Packaged: ${DMG_PATH}"
cat "${DMG_PATH}.sha256"
