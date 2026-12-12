## 2026-12-11 3万語辞書の組み込み

提供された30,000件と既存20語を読み取り専用のSQLite全文索引へ取り込み。検索対象30,012語、原レコード30,020件を保持。旧IDはaliasで重複除外し、既存Collectionのファイル・保存済みカード内容は変更しない。未検証・公開未承認・仮分類・読みなし・難易度未設定はそのまま保持。全語走査を廃止し、候補を絞ってからJSON読込・推論する。

更新手順とデータ監査は [Tools/ML/README.md](../Tools/ML/README.md#3万語の取り込みと索引の更新) と `Snapta/Resources/snapta_dictionary.json` を参照。以下の20語記載は初期実装時の記録。

## 2026-12-11 AIかるた生成の追加

「追加」から手作り／AI作成を選択。AI作成はテーマ・写真・コレクションを入力し、提供辞書20語から関連語を選択する。写真未設定でも「探してみよう」カードとして保存し、写真追加・ユーザー確認で完成できる。Collectionの状態フィルターと関連カード追加、完成済みのみのゲーム起動に対応。

Create ML分類器は同梱。日本語OS埋め込みが利用できない環境では語句検索と表示する。多言語文章モデルとSigLIP2は呼び出し・取得・変換・事前計算・評価の経路を実装したが、大容量の重みは未導入。元辞書は全件未検証の状態を維持。認証済みのDiscover投稿APIはないため、新規カードのアプリ内公開は未接続。

データ契約、実測の分類結果、導入手順、検証範囲は [Tools/ML/README.md](../Tools/ML/README.md) を参照。

## 2026-12-11 UI/UX更新

- 4タブ・既存配色・フォント・カード部品を維持。青海波の描画行数を修正。
- Discoverは検索アイコンと統合フィルター、中央カード、Undo／スキップ／保存、保存先Menu。詳細はタップ、左右スワイプには移動・傾きと軽い触覚。Reduce Motionでは移動と傾きを抑制。
- Collectionはフォルダ一覧とカード一覧を分離。2列カバーグリッド、右上の追加、長押しの編集・共有・削除・複数選択。自作カードを含む「すべてのカード」も保持。
- 本アイコンは独立した既存単語帳への導線だったため、三点メニューに移して機能を維持。
- フォルダ詳細は上部に共有・メニュー・追加・検索・ゲーム開始。2枚未満では開始不可、0枚では開始ボタンを非表示。既存ゲームエンジンの1枚セット対応は維持。
- オリジナル描画画像と実在語の意味を持つ公式32枚を同梱。外部画像の利用なし。画像の実装は`OfficialStarterDeck.swift`。固定UUIDで保存・スキップ履歴を維持し、既存の学習用7語やユーザー保存ファイルには混ぜない。
- 公開カード未設定・公開カード0件・通信失敗を別メッセージで表示し、公式カードは常に利用可能。検索結果0件と全カード閲覧済みも区別。
- 初回でもカルタタブから公式セットで即プレイ可能。Collectionが空ならDiscoverへ移動できる。
- 共有はOS共有シートによるテキスト共有（単語・読み・意味）。公開リンク作成や共同編集は実装しない。
- 保存スキーマ・保存先の記憶・重複排除・原子的保存・破損ファイル保護は既存処理を使用。

検証: iOS Simulator向けビルド、既存CollectionStore／Karuta回帰テスト成功。SimulatorでDiscover起動と背景を確認。GUI操作ツールからSimulatorを取得できず、連続スワイプ・フォルダ操作・VoiceOver読み上げ・実機ハプティクス・オンライン接続は手動確認が必要。

以下は更新前のリリース範囲・接続契約の記録。上記更新がUIの最新仕様。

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
swiftc -module-cache-path /tmp/snapta-swift-cache Snapta/Models/DictionaryWord.swift Snapta/Design/LayoutMetrics.swift Snapta/Models/CollectionStore.swift Snapta/Models/KarutaGame.swift Tests/CollectionStoreTests.swift Tests/KarutaRegressionTests.swift -o /tmp/snapta-collection-tests
/tmp/snapta-collection-tests
```

CollectionStoreのテストはmacOSで動かす。実際のCollectionStoreをそのままコンパイルし、UIKit依存を避けるためカード型のみ最小のテスト用型を使う。保存・再読込・重複排除・Undo・所属移動・カバー・並べ替え・推薦順位・削除・保存失敗・破損保護を検証する。既存KarutaGameViewModelの4枚上限・読み上げ前の入力拒否・誤答・二重回答拒否・成績・1枚セットも検証する。UI／Supabaseの統合テストではない。

検証環境ではビルドとSimulator上での起動に成功。SimulatorのGUIはコンピュータ操作ツールから開けず、画面操作・カメラ・読み上げ・アクセシビリティ・オンラインデータの実機検証は未完了。
