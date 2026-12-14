<div align="center">

<img src="docs/assets/logo.svg" width="88" height="88" alt="iBattery ロゴ" />

# iBattery

**充電はスマートに、メニューバーはすっきりと。**

Apple Silicon MacBook 向けの軽量・ネイティブなオープンソース充電管理アプリ

[![Platform](https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-000000?style=flat-square&logo=apple)](docs/HARDWARE_RESEARCH.md)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-F05138?style=flat-square&logo=swift&logoColor=white)](iBatteryKit/Package.swift)
[![License: GPL-3.0-only](https://img.shields.io/badge/License-GPL--3.0--only-blue?style=flat-square)](LICENSE)
[![CI](https://github.com/makepado/iBat/actions/workflows/ci.yml/badge.svg)](https://github.com/makepado/iBat/actions/workflows/ci.yml)

[English](README.md) · [한국어](README.ko.md) · **日本語**

</div>

---

iBattery は、メニューバーのスペースを最小限に抑えながら MacBook のバッテリー寿命を守るネイティブ充電管理ツールです。充電上限の固定、外出前のワンクリック 100% ブースト、曜日ごとの週間スケジュールだけで、シンプルかつ予測どおりの充電体験を提供します。

## iBattery の特長

- **ネイティブ＆省リソース** — Dock アイコンを表示せずコンパクトな円形リングとしてメニューバーに常駐し、ポップオーバーを閉じている間は UI レンダリングを行いません。
- **検証済みのハードウェア制御** — SMC の充電ゲートへ書き込んだ後は必ずリードバックで実値を検証し、確認できた状態のみを適用済みとして扱います。
- **完全オフライン＆オープンソース** — アカウント登録やテレメトリ、外部通信は一切なく、`GPL-3.0-only` のもとでコードをすべて公開しています。

## 主な機能

### コンパクトなメニューバーリング＆シンプルなポップオーバー
- `18×18` の円形リングゲージひとつで残量と状態（通常はモノクロ、充電中は緑、ブースト中はオレンジ）をひと目で確認できます。
- よく使う **60% / 80% / 100%** のワンタッププリセットと、**50%–100%**（5% 刻み）のスライダーを備えています。
- 非対応の環境や未署名ビルドでは理由を分かりやすく案内し、安全な**読み取り専用モード**で動作します。

### ワンクリックで 100% までブースト（Boost to 100%）
- 長時間電源なしで使いたいときにワンクリックで上限を `100%` へ引き上げ、満充電になると強制放電することなく元のスケジュールまたはデフォルト上限へ自動で戻ります。
- アプリ再起動、電源アダプタの抜き差し、スリープ／スリープ解除後も一貫して状態を維持します。

### 週間充電スケジュール
- 曜日と時間帯ごとに複数のルールを設定でき、日付をまたぐスケジュール（`22:00–06:00`）にも対応します。
- ルール同士の重複を自動チェックし、システムのタイムゾーン変更やサマータイム（DST）に合わせて単一のウォールクロックタイマーで動作します。

## 互換性

| 項目 | 対応内容 |
| :--- | :--- |
| **対応環境** | **macOS 14 Sonoma** 以降を搭載した **Apple Silicon MacBook (`arm64`)** |
| **SMC バックエンド** | `CHTE`（4 バイトゲート — 新しい Apple Silicon / Sequoia・Tahoe） · `CH0B` + `CH0C`（1 バイトゲート — M1 / M2 / 初期 M3） |
| **読み取り専用フォールバック** | Intel Mac、バッテリー非搭載のデスクトップ Mac、未署名ローカルビルド、`kIOReturnNotPrivileged` 制限ファームウェアでは安全に読み取り専用で動作 |
| **macOS 26.4+ との共存** | iBattery が読み取り専用の状態では、macOS 標準の充電上限機能（80–100%）がそのまま正常に動作 |

ファームウェアごとの詳細な調査結果は [ハードウェア調査・互換性ドキュメント](docs/HARDWARE_RESEARCH.md) をご覧ください。

## 仕組み

1. **非特権アプリ (`iBattery`)** — `IOKit` の RunLoop 通知（`IOPSNotificationCreateRunLoopSource`）でバッテリー変化を受け取り、[`ChargePolicyResolver`](iBatteryKit/Sources/iBatteryCore/Policy/ChargePolicyResolver.swift) が **ブースト > 週間スケジュール > デフォルト上限** の優先順位で目標値を決定します。
2. **特権ヘルパー (`iBatteryHelper`)** — `SMAppService.daemon` として登録され、同じ Apple Developer チームで署名された `iBattery` アプリからの XPC 接続のみを受け入れます（`setCodeSigningRequirement`）。
3. **検証付き制御** — 3% のヒステリシス幅で SMC 充電ゲートを切り替え、すべての書き込み後にリードバック検証を実施します。`100%` 未満の上限設定中にスリープへ入る際は過充電を防ぐため充電を一時停止し、終了時には標準設定へ復元します。

詳細は [アーキテクチャ](docs/ARCHITECTURE.md) および [パフォーマンス](docs/PERFORMANCE.md) を参照してください。

## インストールとソースからのビルド

署名・公証済みの `.dmg` リリースは [GitHub Releases](https://github.com/makepado/iBat/releases) に公開予定です。それまでは Xcode からソースコードをビルドして実行できます。

```bash
git clone https://github.com/makepado/iBat.git
cd iBat

# コアロジックのテストおよびローカライズ検証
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

# Release .app とローカル検証用 .dmg の作成
bash scripts/build-app.sh
bash scripts/package-dmg.sh
```

> **注意:** チーム署名のないローカルビルドでは、セキュリティ保護のため特権ヘルパーが XPC 接続を拒否し**読み取り専用モード**として動作します。実機での SMC 制御を試すには、Xcode で `iBattery` と `iBatteryHelper` の両ターゲットに Apple Developer Team を設定してビルドしてください。詳しくは [ビルド・配布ガイド](docs/BUILD_AND_DISTRIBUTION.md) を参照してください。

## ローカライズ

Apple の String Catalog（[`Localizable.xcstrings`](iBattery/Localization/Localizable.xcstrings)）と `LocalizedStringResource` により、**日本語 (`ja`)**・**English (`en`)**・**한국어 (`ko`)** の 3 言語を完全サポートしています。**設定 → 言語**から切り替えると即座に表示へ反映されます。

## プライバシーとセキュリティ

- **完全オフライン**: ネットワーク通信、クラウド同期、テレメトリ、クラッシュレポート SDK を一切含まず、設定データはローカルの `UserDefaults` のみに保存されます。
- **最小権限の設計**: `iBatteryHelper` は必要最小限の 4 つの XPC メソッドのみを公開し、呼び出し元のチーム署名を確認したうえで動作します。シェルコマンドの実行や無関係なファームウェア設定の変更は一切行いません。脆弱性の報告は [SECURITY.md](SECURITY.md) をご覧ください。

## コントリビューションとライセンス

バグ報告、翻訳の改善、ハードウェア互換性レポート、プルリクエストを歓迎します（CLA の署名は不要です）。詳細は [CONTRIBUTING.md](CONTRIBUTING.md) と [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) をご覧ください。

**GNU General Public License v3.0 only**（`GPL-3.0-only`）の下で公開されています。全文は [LICENSE](LICENSE) をご確認ください。

## 謝辞

macOS バッテリー制御に関する研究と知見を公開してくださっているオープンソースコミュニティに感謝します。

- [charlie0129/batt](https://github.com/charlie0129/batt) — Apple Silicon SMC キーおよび macOS ファームウェア互換性の調査
- [Ednk-1312/BatteryControl](https://github.com/Ednk-1312/BatteryControl) — Swift デーモン構成および XPC 検証の知見
- [killerk3emstar/OpenDente](https://github.com/killerk3emstar/OpenDente) — `SMAppService` XPC ヘルパー構成および SMC 構造体レイアウトの知見
