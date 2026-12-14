<div align="center">

<img src="docs/assets/logo.svg" width="88" height="88" alt="iBattery 로고" />

# iBattery

**충전은 똑똑하게, 메뉴바는 가볍게.**

Apple Silicon MacBook을 위한 네이티브 오픈소스 배터리 충전 관리 앱

[![Platform](https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-000000?style=flat-square&logo=apple)](docs/HARDWARE_RESEARCH.md)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-F05138?style=flat-square&logo=swift&logoColor=white)](iBatteryKit/Package.swift)
[![License: GPL-3.0-only](https://img.shields.io/badge/License-GPL--3.0--only-blue?style=flat-square)](LICENSE)
[![CI](https://github.com/makepado/iBat/actions/workflows/ci.yml/badge.svg)](https://github.com/makepado/iBat/actions/workflows/ci.yml)

[English](README.md) · **한국어** · [日本語](README.ja.md)

</div>

---

iBattery는 메뉴바 자리를 최소한으로 차지하면서 MacBook 배터리 수명을 지켜주는 네이티브 충전 관리 도구입니다. 원하는 충전 상한을 한 번 정해두거나, 외출 전 원클릭으로 100%까지 부스트하고, 요일별 반복 예약으로 충전을 자동으로 맡길 수 있습니다.

## 왜 iBattery인가요

- **네이티브하고 가벼운 동작** — Dock 아이콘 없이 컴팩트한 원형 링으로 메뉴바에 머물며, 팝오버를 닫아둔 동안에는 UI 렌더링을 완전히 비워 자원을 거의 쓰지 않습니다.
- **검증된 하드웨어 제어** — SMC에 충전 제한을 기록한 뒤 반드시 실제 값을 다시 읽어(read-back) 확인될 때만 적용 완료로 반영합니다.
- **100% 오프라인 오픈소스** — 계정, 분석 도구, 외부 네트워크 통신 없이 내 Mac 안에서만 동작하며 `GPL-3.0-only`로 투명하게 공개됩니다.

## 주요 기능

### 한눈에 들어오는 메뉴바 링 & 간결한 팝오버
- `18×18` 원형 링 게이지 하나로 배터리 잔량과 상태(일반 모노크롬, 충전 중 초록색, 부스트 주황색)를 바로 확인할 수 있습니다.
- 자주 쓰는 **60% / 80% / 100%** 원탭 프리셋과 **50%–100%**(5% 단위) 슬라이더를 함께 제공합니다.
- 지원되지 않는 환경이나 미서명 빌드에서는 원인을 안내하며 안전한 **읽기 전용 모드**로 동작합니다.

### 원클릭 100% 부스트 (Boost to 100%)
- 하루 종일 전원 없이 써야 할 때 버튼 한 번으로 상한을 `100%`까지 올렸다가, 완충되면 강제 방전 없이 기존 예약이나 기본 상한으로 자동 복귀합니다.
- 앱 재시작, 어댑터 분리/재연결, 잠자기/깨우기 이후에도 부스트 상태를 일관되게 유지합니다.

### 주간 반복 충전 예약
- 요일과 시간대별로 여러 예약 규칙을 등록할 수 있으며, 자정을 넘는 시간대(`22:00–06:00`)도 자연스럽게 처리합니다.
- 규칙 간 시간 중복을 미리 검증하고, 시스템 시간대·서머타임(DST) 변경에 맞춰 단일 벽시계 타이머로 효율적으로 동작합니다.

## 호환성

| 항목 | 지원 내용 |
| :--- | :--- |
| **지원 환경** | **macOS 14 Sonoma** 이상을 실행하는 **Apple Silicon MacBook (`arm64`)** |
| **SMC 백엔드** | `CHTE` (4바이트 게이트 — 최신 Apple Silicon / Sequoia·Tahoe) · `CH0B` + `CH0C` (1바이트 게이트 — M1, M2, 초기 M3) |
| **읽기 전용 폴백** | Intel Mac, 배터리가 없는 데스크톱 Mac, 팀 서명 없는 로컬 빌드, `kIOReturnNotPrivileged` 제한 펌웨어에서는 안전하게 읽기 전용으로 동작 |
| **macOS 26.4+ 공존** | iBattery가 읽기 전용 상태일 때는 macOS 기본 충전 제한(80–100%)이 방해 없이 정상 동작 |

펌웨어별 세부 호환성은 [하드웨어 리서치 문서](docs/HARDWARE_RESEARCH.md)에서 확인할 수 있습니다.

## 동작 방식

1. **비특권 앱 (`iBattery`)** — `IOKit` 런루프 알림(`IOPSNotificationCreateRunLoopSource`)으로 배터리 변화를 감지하고, [`ChargePolicyResolver`](iBatteryKit/Sources/iBatteryCore/Policy/ChargePolicyResolver.swift)가 **부스트 > 주간 예약 > 기본 상한** 순으로 목표치를 결정합니다.
2. **권한 도우미 (`iBatteryHelper`)** — `SMAppService.daemon`으로 등록되며, 동일한 Apple Developer 팀으로 서명된 `iBattery` 앱의 XPC 연결만 허용합니다(`setCodeSigningRequirement`).
3. **검증된 제어** — 3% 히스테리시스 루프로 SMC 충전 게이트를 전환하고 매 쓰기 직후 값을 다시 읽어 확인합니다. `100%` 미만 상한에서 잠자기에 들어가면 과충전을 막기 위해 충전을 일시 중지하며, 앱 종료 시 macOS 기본 상태로 복원합니다.

자세한 구조는 [아키텍처](docs/ARCHITECTURE.md) 및 [성능 문서](docs/PERFORMANCE.md)를 참고하세요.

## 설치 및 소스에서 빌드

공식 서명 및 공증된 `.dmg` 배포판은 [GitHub Releases](https://github.com/makepado/iBat/releases)에 게시될 예정입니다. 그전까지는 Xcode를 통해 소스에서 바로 빌드해 실행할 수 있습니다.

```bash
git clone https://github.com/makepado/iBat.git
cd iBat

# 코어 로직 테스트 및 다국어 검증
swift test --package-path iBatteryKit
python3 scripts/verify-localizations.py

# macOS 앱 테스트 (서명 없는 로컬 빌드)
xcodebuild test \
  -project iBattery.xcodeproj \
  -scheme iBattery \
  -configuration Debug \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="" \
  CODE_SIGN_IDENTITY="-"

# Release .app 및 로컬 개발용 .dmg 패키징
bash scripts/build-app.sh
bash scripts/package-dmg.sh
```

> **참고:** 팀 서명이 없는 로컬 빌드에서는 보안상 권한 도우미가 XPC 연결을 거부하므로 **읽기 전용 모드**로 동작합니다. 실기기 SMC 제어를 테스트하려면 Xcode에서 `iBattery`와 `iBatteryHelper` 타깃에 개발자 팀을 지정해 빌드하세요. 자세한 내용은 [빌드 및 배포 가이드](docs/BUILD_AND_DISTRIBUTION.md)를 참고하세요.

## 다국어 지원

Apple String Catalog([`Localizable.xcstrings`](iBattery/Localization/Localizable.xcstrings))와 `LocalizedStringResource` 기반으로 **한국어 (`ko`)**, **English (`en`)**, **日本語 (`ja`)**를 완전 지원합니다. **설정 → 언어**에서 바꾸면 앱 화면에 즉시 반영됩니다.

## 개인정보 보호 및 보안

- **100% 오프라인 동작**: 네트워크 요청, 클라우드 동기화, 원격 분석·오류 수집 SDK를 일절 포함하지 않으며 모든 설정은 로컬 `UserDefaults`에만 저장됩니다.
- **최소 권한 설계**: `iBatteryHelper`는 최소 범위의 XPC 메서드 4개만 노출하고 호출자의 팀 서명을 검증하며, 셸 명령 실행이나 무관한 펌웨어 수정을 절대 하지 않습니다. 취약점 제보는 [SECURITY.md](SECURITY.md)를 확인해 주세요.

## 기여하기 및 라이선스

버그 제보, 번역 개선, 하드웨어 호환성 보고, PR 모두 환영하며 별도의 CLA 서명은 필요하지 않습니다. [CONTRIBUTING.md](CONTRIBUTING.md)와 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)를 참고해 주세요.

본 프로젝트는 **GNU General Public License v3.0 only** (`GPL-3.0-only`) 라이선스로 배포됩니다. 전문은 [LICENSE](LICENSE)에서 확인할 수 있습니다.

## 감사의 말

Apple Silicon 배터리 제어 연구를 공개해 준 오픈소스 커뮤니티에 감사드립니다.

- [charlie0129/batt](https://github.com/charlie0129/batt) — Apple Silicon SMC 키 및 macOS 펌웨어 호환성 분석
- [Ednk-1312/BatteryControl](https://github.com/Ednk-1312/BatteryControl) — Swift 데몬 구조 및 XPC 검증 설계 참고
- [killerk3emstar/OpenDente](https://github.com/killerk3emstar/OpenDente) — `SMAppService` XPC 헬퍼 구성 및 SMC 구조체 레이아웃 참고
