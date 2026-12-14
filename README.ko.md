<div align="center">

<img src="docs/assets/logo.svg" width="96" height="96" alt="iBattery 로고" />

# iBattery

**더 스마트한 충전, 간결한 완성도.**

가볍고 네이티브한 오픈소스 macOS 배터리 충전 관리 도구

[![Platform](https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-000000?style=flat-square&logo=apple)](docs/HARDWARE_RESEARCH.md)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-F05138?style=flat-square&logo=swift&logoColor=white)](iBatteryKit/Package.swift)
[![License: GPL-3.0-only](https://img.shields.io/badge/License-GPL--3.0--only-blue?style=flat-square)](LICENSE)
[![CI](https://github.com/makepado/iBat/actions/workflows/ci.yml/badge.svg)](https://github.com/makepado/iBat/actions/workflows/ci.yml)

[English](README.md) | **한국어** | [日本語](README.ja.md)

</div>

---

## 1. 개요

iBattery는 macOS 메뉴 막대에서 깔끔하게 동작하는 네이티브 배터리 충전 관리 앱입니다. **사용자 지정 충전 한도**, **원클릭 100% 부스트**, **주간 반복 충전 예약**이라는 세 가지 핵심 기능에만 집중해 배터리 수명 관리와 예측 가능한 충전 경험을 제공합니다.

Dock 아이콘을 차지하지 않으며, 불필요한 폴링이나 텔레메트리, 계정 연동, 외부 서버 통신 없이 완전히 로컬에서 동작합니다. 하드웨어 상태가 실제로 검증(read-back)된 경우에만 적용 완료로 표시합니다.

## 2. 주요 기능

- **사용자 지정 충전 한도 (50%–100%, 5% 단위)**
  - 기본 한도는 `80%`이며, 검증된 Apple Silicon SMC 제어가 가능한 환경에서는 `60%`를 포함해 `50%`까지 설정할 수 있습니다.
  - **요청된 정책**과 **하드웨어 적용 한도**를 명확히 구분하여 표시합니다.
  - 지원되지 않는 기기나 펌웨어에서는 원인을 안내하고 안전한 읽기 전용 모드로 동작합니다.
- **원클릭 100% 부스트 (Boost to 100%)**
  - 버튼 한 번으로 일시적으로 `100%`까지 충전을 허용한 뒤, 도달 즉시 기존 예약 또는 기본 충전 한도를 자동으로 복원합니다(강제 방전 없음).
  - 앱 재시작, 전원 어댑터 분리/재연결, 잠자기/깨우기 이후에도 상태를 일관되게 유지합니다.
- **주간 반복 충전 예약**
  - 여러 개의 요일·시간대 규칙을 등록할 수 있으며, 자정을 넘는 시간대(`22:00–06:00`)와 시스템 시간대 및 서머타임(DST)을 정확히 처리합니다.
  - 규칙 간 시간 중복을 검증하고 단일 벽시계 타이머로 효율적으로 동작합니다.

## 3. 스크린샷

실제 Apple Silicon Mac 환경에서 앱을 실행해 메뉴 막대 팝오버와 설정 창을 캡처한 뒤 `docs/assets/`에 추가할 예정입니다.

## 4. 설치

공식 서명 및 공증된 릴리즈가 게시되면 [GitHub Releases](https://github.com/makepado/iBat/releases)에서 `.dmg` 파일을 내려받을 수 있습니다.

릴리즈 게시 전에는 아래 [소스에서 빌드](#7-소스에서-빌드) 또는 [빌드 및 배포 가이드](docs/BUILD_AND_DISTRIBUTION.md)를 참고해 Xcode로 직접 빌드할 수 있습니다.

## 5. 호환성

- **대상 환경**: **macOS 14 Sonoma** 이상을 실행하는 **Apple Silicon MacBook (`arm64`)**
- **지원 SMC 백엔드**:
  - `CHTE` (4바이트 게이트 — 최신 Apple Silicon / Sequoia·Tahoe 펌웨어)
  - `CH0B` + `CH0C` (1바이트 게이트 — M1, M2 및 초기 M3 펌웨어)
- **읽기 전용 폴백**:
  - Intel Mac, 배터리가 없는 데스크톱 Mac, 팀 서명이 없는 로컬 빌드, `com.apple.private.iokit.soc-limit` 권한 제한(`kIOReturnNotPrivileged`)이 걸린 펌웨어에서는 안전하게 **읽기 전용 모드**로 동작합니다.
- **macOS 26.4+ 기본 충전 한도 공존**: iBattery의 하드웨어 제어를 끄거나 읽기 전용 상태일 때는 macOS 기본 충전 관리(80–100%)가 방해 없이 동작합니다.

자세한 내용은 [하드웨어 리서치 및 호환성 문서](docs/HARDWARE_RESEARCH.md)를 참고하세요.

## 6. 동작 방식

1. **비특권 앱 (`iBattery`)**: `IOKit` 런루프 알림(`IOPSNotificationCreateRunLoopSource`)으로 배터리 상태 변화를 감지하고 [`ChargePolicyResolver`](iBatteryKit/Sources/iBatteryCore/Policy/ChargePolicyResolver.swift)가 **부스트 > 주간 예약 > 기본 한도** 순으로 정책을 결정합니다.
2. **권한 도우미 (`iBatteryHelper`)**: `SMAppService.daemon`으로 등록되며, 동일한 Apple Developer 팀 서명을 가진 `iBattery` 앱의 XPC 연결만 허용합니다(`setCodeSigningRequirement`).
3. **검증된 제어**: 3% 히스테리시스 루프로 SMC 충전 게이트를 제어하고 매 쓰기마다 즉시 값을 다시 읽어 검증합니다. `100%` 미만 한도에서 잠자기에 들어갈 때는 과충전을 막기 위해 충전을 일시 중지하며, 앱 종료 시 macOS 기본 상태로 복원합니다.

## 7. 소스에서 빌드

```bash
git clone https://github.com/makepado/iBat.git
cd iBat

# 코어 로직 테스트 및 다국어 검증
swift test --package-path iBatteryKit
python3 scripts/verify-localizations.py

# macOS 앱 테스트 (서명 없는 로컬 개발 빌드)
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

> **참고:** 팀 서명이 없는 로컬 빌드에서는 보안상 권한 도우미가 XPC 연결을 거부하므로 읽기 전용 및 설정의 **시뮬레이션 모드**로 동작합니다. 실기기 SMC 제어를 테스트하려면 Xcode에서 `iBattery`와 `iBatteryHelper` 타깃에 개발자 팀을 지정해 빌드하세요.

## 8. 다국어 지원

Apple String Catalog([`Localizable.xcstrings`](iBattery/Localization/Localizable.xcstrings))와 `LocalizedStringResource`를 사용해 **English (`en`)**, **한국어 (`ko`)**, **日本語 (`ja`)** 세 언어를 100% 지원합니다.

**설정 → 언어**에서 **시스템 기본값**, **English**, **한국어**, **日本語** 중 선택하면 앱 화면이 즉시 반영됩니다.

## 9. 기여하기

버그 제보, 번역 개선, 하드웨어 호환성 보고, PR을 환영합니다. 별도의 CLA 서명은 요구하지 않습니다. 자세한 내용은 [CONTRIBUTING.md](CONTRIBUTING.md) 및 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)를 참고하세요.

## 10. 개인정보 보호

iBattery는 **100% 오프라인**으로 동작합니다.
- 네트워크 요청 및 클라우드 동기화 없음
- 원격 분석, 통계, 오류 수집 SDK 미포함
- 모든 설정과 예약 데이터는 로컬 `UserDefaults`에만 저장

## 11. 보안

권한 도우미는 최소 범위의 XPC 메서드만 노출하며, 서명되지 않은 호출자를 차단하고 셸 명령 실행이나 무관한 펌웨어 수정을 절대 수행하지 않습니다. 취약점 제보는 [SECURITY.md](SECURITY.md)를 확인하세요.

## 12. 라이선스

**GNU General Public License v3.0 only** (`GPL-3.0-only`) 라이선스로 배포됩니다. 전체 전문은 [LICENSE](LICENSE)에서 확인할 수 있습니다.

## 13. 감사의 말

다음 오픈소스 프로젝트들의 Apple Silicon 배터리 제어 연구에 깊은 감사를 전합니다.
- [charlie0129/batt](https://github.com/charlie0129/batt) — Apple Silicon SMC 키 및 macOS 펌웨어 호환성 분석
- [Ednk-1312/BatteryControl](https://github.com/Ednk-1312/BatteryControl) — Swift 데몬 구조 및 XPC 검증 설계 참고
- [killerk3emstar/OpenDente](https://github.com/killerk3emstar/OpenDente) — `SMAppService` XPC 헬퍼 구성 및 SMC 구조체 레이아웃 참고
