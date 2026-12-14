<div align="center">

<img src="docs/assets/logo.svg" width="96" height="96" alt="iBattery ロゴ" />

# iBattery

**スマートな充電管理を、美しくシンプルに。**

軽量・ネイティブなオープンソース macOS バッテリー充電管理アプリ

[![Platform](https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-000000?style=flat-square&logo=apple)](docs/HARDWARE_RESEARCH.md)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-F05138?style=flat-square&logo=swift&logoColor=white)](iBatteryKit/Package.swift)
[![License: GPL-3.0-only](https://img.shields.io/badge/License-GPL--3.0--only-blue?style=flat-square)](LICENSE)
[![CI](https://github.com/makepado/iBat/actions/workflows/ci.yml/badge.svg)](https://github.com/makepado/iBat/actions/workflows/ci.yml)

[English](README.md) | [한국어](README.ko.md) | **日本語**

</div>

---

## 1. 概要

iBattery は、MacBook のバッテリー充電をシンプルかつ確実に管理するためのネイティブ macOS メニューバーアプリです。**充電上限の設定**、**ワンクリックで 100% までブースト**、**週間繰り返しスケジュール**の 3 つの機能だけに絞り込み、軽量で予測可能な充電動作を実現しています。

常駐 Dock アイコンは表示せず、無用なポーリング、テレメトリ、アカウント登録、外部通信は一切行いません。ハードウェアへの書き込みは必ずリードバック検証を行い、確認された状態のみを適用済みとして表示します。

## 2. 主な機能

- **カスタム充電上限（50%–100%、5% 刻み）**
  - 初期上限は `80%` で、検証済みの Apple Silicon SMC 制御が利用可能な場合は `60%` を含む `50%` まで設定できます。
  - **設定ポリシー**と**ハードウェア確認済みの上限**を明確に区別して表示します。
  - 非対応機種では理由を分かりやすく案内し、読み取り専用モードで動作します。
- **ワンクリックで 100% までブースト（Boost to 100%）**
  - 一時的に上限を `100%` へ引き上げ、到達後に有効なスケジュールまたはデフォルト上限へ自動的に戻します（強制放電は行いません）。
  - アプリ再起動、電源アダプタの抜き差し、スリープ／スリープ解除後も一貫して状態を維持します。
- **週間充電スケジュール**
  - 複数の曜日・時間帯ルールを作成でき、日付をまたぐ設定（`22:00–06:00`）やシステムのタイムゾーンおよびサマータイム（DST）に対応します。
  - ルール間の重複検証と、単一のウォールクロックタイマーによるイベント駆動スケジューリングを備えています。

## 3. スクリーンショット

実機の Apple Silicon Mac 上でアプリを起動し、メニューバーポップオーバーおよび設定ウィンドウを撮影した画像を今後 `docs/assets/` に追加予定です。

## 4. インストール

署名・公証済みの公開リリースが作成された後、[GitHub Releases](https://github.com/makepado/iBat/releases) から `.dmg` をダウンロードできるようになります。

それまでは [ソースからのビルド](#7-ソースからのビルド) および [ビルド・配布ガイド](docs/BUILD_AND_DISTRIBUTION.md) を参照して Xcode からビルドしてください。

## 5. 互換性

- **対応環境**: **macOS 14 Sonoma** 以降を搭載した **Apple Silicon MacBook (`arm64`)**
- **SMC バックエンド**:
  - `CHTE`（4 バイトゲート — 新しい Apple Silicon / Sequoia・Tahoe 以降のファームウェア）
  - `CH0B` + `CH0C`（1 バイトゲート — M1 / M2 / 初期 M3 ファームウェア）
- **読み取り専用フォールバック**:
  - Intel Mac、バッテリー非搭載のデスクトップ Mac、未署名／アドホックビルド、`com.apple.private.iokit.soc-limit` により制限されたファームウェア（`kIOReturnNotPrivileged`）では安全に**読み取り専用モード**へ切り替わります。
- **macOS 26.4 以降の標準充電上限との共存**: iBattery のハードウェア制御がオフまたは読み取り専用の場合、macOS 標準の充電上限機能（80–100%）が妨げられることなく動作します。

詳細は [ハードウェア調査・互換性ドキュメント](docs/HARDWARE_RESEARCH.md) をご覧ください。

## 6. 仕組み

1. **非特権アプリ (`iBattery`)**: `IOKit` の RunLoop 通知（`IOPSNotificationCreateRunLoopSource`）でバッテリー変化を受け取り、[`ChargePolicyResolver`](iBatteryKit/Sources/iBatteryCore/Policy/ChargePolicyResolver.swift) が **ブースト > 週間スケジュール > デフォルト上限** の優先順位で目標値を決定します。
2. **特権ヘルパー (`iBatteryHelper`)**: `SMAppService.daemon` として登録され、同じ Apple Developer チームで署名された `iBattery` アプリからの XPC 接続のみを受け入れます（`setCodeSigningRequirement`）。
3. **検証付き制御**: 3% のヒステリシス幅で充電ゲートを切り替え、すべての書き込み後にリードバック検証を実施します。`100%` 未満の上限設定中にスリープへ入る際は過充電を防ぐため充電を一時停止し、アプリ終了時には標準設定へ復元します。

## 7. ソースからのビルド

```bash
git clone https://github.com/makepado/iBat.git
cd iBat

# コアロジックテストおよびローカライズ検証
swift test --package-path iBatteryKit
python3 scripts/verify-localizations.py

# macOS アプリのビルドとテスト（未署名ローカルビルド）
xcodebuild test \
  -project iBattery.xcodeproj \
  -scheme iBattery \
  -configuration Debug \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="" \
  CODE_SIGN_IDENTITY="-"

# Release .app と未署名開発用 .dmg の作成
bash scripts/build-app.sh
bash scripts/package-dmg.sh
```

> **注意:** チーム署名のないビルドでは、安全のため特権ヘルパーが XPC 接続を拒否するため、アプリは読み取り専用および設定内の**シミュレーションモード**として動作します。実機 SMC 制御を検証するには、Xcode で `iBattery` と `iBatteryHelper` の両方に Apple Developer Team を設定してください。

## 8. ローカライズ

Apple の String Catalog（[`Localizable.xcstrings`](iBattery/Localization/Localizable.xcstrings)）と `LocalizedStringResource` を用い、**English (`en`)**、**한국어 (`ko`)**、**日本語 (`ja`)** の 3 言語を完全サポートしています。

**設定 → 言語** から **システムデフォルト** / **English** / **한국어** / **日本語** を切り替えると、アプリ内の表示が即座に更新されます。

## 9. コントリビューション

バグ報告、翻訳の改善、ハードウェア互換性レポート、プルリクエストを歓迎します（CLA の署名は不要です）。詳細は [CONTRIBUTING.md](CONTRIBUTING.md) および [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) をご覧ください。

## 10. プライバシー

iBattery は**完全にオフライン**で動作します。
- ネットワーク通信やクラウド同期は一切なし
- テレメトリ、解析、クラッシュレポート SDK 不使用
- 設定とスケジュールはローカルの `UserDefaults` にのみ保存

## 11. セキュリティ

特権ヘルパーは最小限の XPC メソッドのみを公開し、未署名の呼び出し元を拒否します。シェルコマンドの実行や無関係なファームウェア設定の変更は行いません。脆弱性の報告については [SECURITY.md](SECURITY.md) を参照してください。

## 12. ライセンス

**GNU General Public License v3.0 only**（`GPL-3.0-only`）の下で公開されています。全文は [LICENSE](LICENSE) をご確認ください。

## 13. 謝辞

本プロジェクトは、macOS バッテリー管理に関するオープンソースコミュニティの知見を参考に設計されています。
- [charlie0129/batt](https://github.com/charlie0129/batt) — Apple Silicon SMC キーおよび macOS ファームウェア互換性に関する調査
- [Ednk-1312/BatteryControl](https://github.com/Ednk-1312/BatteryControl) — Swift デーモン構成および XPC 検証の知見
- [killerk3emstar/OpenDente](https://github.com/killerk3emstar/OpenDente) — `SMAppService` XPC ヘルパー構成および SMC 構造体レイアウトの知見
