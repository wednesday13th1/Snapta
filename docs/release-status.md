# リリース拡張の実装状況

この変更はPhase 1の端末内機能と公開フィードの読み取りクライアントです。全Phaseを完了した状態ではありません。

## 実装済み

- SwiftUI、SnaptaTheme、PaperPanel、既存のKarutaCardViewとゲームを再利用。
- 4タブを維持。Discover / カルタ / 追加 / Collection。従来ホームはカルタの「今日のことば」、従来単語帳はCollectionの「単語帳」から開ける。
- アカウントなしのカード作成・Collection・かるたを維持。
- 公開カード取得、1枚表示、意味・カテゴリー・言語・作成者・読み、詳細、左右スワイプ、保存／スキップボタン、Undo。
- 長押し／フォルダボタンで保存先を選択。既定のSavedと最後の保存先を永続化。
- For You / Trending / New。取得カードのカテゴリー／言語絞り込みと単語・読み・意味検索。
- 保存／閲覧履歴のカテゴリーと言語一致に基づく決定的な推薦。保存済み／スキップ済みカードを除外。
- 自作・保存カードの統合一覧。名前のみでフォルダ作成、改名、削除、順序変更、カード追加・移動・除外、複数選択。
- カバーの自動選択／カード長押しから手動設定。
- カードIDの多対多参照。複数フォルダに登録しても画像を複製しない。
- フォルダ／複数フォルダ／Collection全体から既存のソロかるたを起動。ゲームは従来通り1回最大4枚。
- 一覧からの削除は端末内のカード削除、フォルダ内の「外す」は所属のみ削除。フォルダ削除ではカードを保持。
- 原子的なCollection保存、書き込み失敗時の変更取り消し、破損ファイルの上書き防止。既存カードの保存ファイルには移行・変更を加えない。

## 未実装・リリースを妨げる項目

Phase 1もオンライン部分は未完了。公開データなしでダミー投稿は表示しない。

- Snapta専用Supabaseプロジェクト、DBスキーマとRLS、匿名認証・既存端末データ同期・登録後の引き継ぎ、Storage、サーバー側レート制限。
- 公開フィードのページング（現状は最新100枚を取得し端末で順位付け）。Trendingはサーバーが提供する累計saves順であり、期間集計は未実装。
- フォルダの公開／非公開切り替え（現在のフォルダはすべて端末内の非公開）。
- Phase 2: Private / Unlisted / Publicの発行操作、URL・QR・OS共有、共有リンク解決、Remixと原作者参照。
- Phase 3: Next.js Web版、Ghost Battle、固定出題順と対戦記録。
- Phase 4: Duel / Folder Battle / Local Battle、Realtime、サーバー側の採点と勝敗判定、対戦後収集。
- Phase 5: Daily Discovery / Mystery Card / 収集統計。
- 通報、ブロック、著作権・再利用許可の編集、公開画像のメタデータ除去パイプライン。

公開カードは端末保存時のスナップショット。作者の後日の変更や削除を同期する仕組みは未実装。公開投稿、画像アップロード、偽の対戦ルーム、未実装モードの操作ボタンは追加していない。

## Supabase公開フィード接続契約

対象プロジェクトは未指定。接続された一覧には停止中の別用途プロジェクトしかなかったため、既存プロジェクトの再開／変更や新規有料リソース作成は行っていない。

将来iOSのビルド設定からInfo.plistへ次を渡す:

- `SNAPTA_SUPABASE_URL`: 対象プロジェクトのHTTPS URL。
- `SNAPTA_SUPABASE_PUBLISHABLE_KEY`: `sb_publishable_`で始まる公開可能キー。service_roleや秘密キーはアプリに入れない。

`DiscoveryService`は`GET /rest/v1/cards`を読む。列契約:

| 列 | 型／用途 |
| --- | --- |
| id | UUID（カードIDの正本） |
| entry | KarutaEntry互換JSON。画像が必要な場合は現在のimageData形式（Base64）。同じデータをフォルダへ複製しない |
| creator | 表示用作成者名 |
| language | 表示言語の名前または言語コード |
| created_at | ISO 8601 timestamp |
| saves | サーバー管理の保存数、整数 |
| allows_remix | Boolean。許可メタデータのみ保持し、Remix操作はまだ公開しない |
| visibility | private / unlisted / public。既定はprivate |

entry JSONの必須キーは`id`, `word`, `reading`, `imageTitle`, `symbol`, `isUserCreated`。その他のKarutaEntryフィールドは任意。外側のidをカードIDとして採用する。

この契約はDBマイグレーションではない。テーブルを作成する際はRLSを必ず有効化し、未認証のSELECTは公開・審査済みのカードだけを許可する。クライアントの`visibility=eq.public`はセキュリティ境界にならない。所有者、原作者、Remix参照、画像パスを正規化し、表示名・保存数・審査状態のクライアント改ざんを許可しないこと。非公開データやEXIFを公開APIに含めないこと。

APIのURLやキーを設定するだけでは、未実装の認証・公開投稿・共有・対戦は有効にならない。

## 検証

```sh
xcodebuild -project Snapta.xcodeproj -scheme Snapta -sdk iphonesimulator -configuration Debug -derivedDataPath /tmp/snapta-build CODE_SIGNING_ALLOWED=NO build
swiftc -module-cache-path /tmp/snapta-swift-cache Snapta/Models/CollectionStore.swift Snapta/Models/KarutaGame.swift Tests/CollectionStoreTests.swift Tests/KarutaRegressionTests.swift -o /tmp/snapta-collection-tests
/tmp/snapta-collection-tests
```

CollectionStoreのテストはmacOSで動かす。実際のCollectionStoreをそのままコンパイルし、UIKit依存を避けるためカード型のみ最小のテスト用型を使う。保存・再読込・重複排除・Undo・所属移動・カバー・並べ替え・推薦順位・削除・保存失敗・破損保護を検証する。既存KarutaGameViewModelの4枚上限・読み上げ前の入力拒否・誤答・二重回答拒否・成績・1枚セットも検証する。UI／Supabaseの統合テストではない。

検証環境ではビルドとSimulator上での起動に成功。SimulatorのGUIはコンピュータ操作ツールから開けず、画面操作・カメラ・読み上げ・アクセシビリティ・オンラインデータの実機検証は未完了。
