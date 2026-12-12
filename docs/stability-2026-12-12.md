# クラッシュ・レイアウト確認（2026-12-12）

## 対応

- 最後のユーザーカードを削除して一覧が空になっても、表示用参照が配列の範囲外にアクセスしない。表示用の代替カードを保存データへ追加しない。
- 保存失敗時の `assertionFailure` を廃止。直前に保存できた状態へ戻し、入力画面を閉じず、再試行できるようにした。読み込めない既存ファイルは上書きしない。旧UserDefaultsからの移行は書き込み成功後だけ旧値を消す。
- キーボード／画面サイズ変更時の負数・非有限サイズをカード、ゲーム盤面、背景描画へ渡さない。背景の浮動小数点→整数変換を保護した。
- ゲームへ渡す同一IDのカードをメモリー上で重複除外。保存ファイルやルールは変更しない。
- 作成画面の補助キーボードツールバーを標準の完了キーと既存の背景タップへ整理し、入力欄ごとにフォーカスを管理。
- 最大文字サイズで速度の数値が途中改行しないようにした。操作アイコンだけ拡大上限を設け、本文やカードの文字は縮小しない。タップ領域は44pt以上を維持。

## 確認方法

通常のアプリとは別IDの `com.snapta.uiqa` をシミュレーター上で使用。保存失敗はQA専用画面と一時ファイルで再現し、ユーザーの保存領域や辞書は削除・リセットしていない。実機検証は実施していない。

アプリ本体の既存クラッシュレポートは見つからず、利用者が遭遇したクラッシュと同一原因だとは断定していない。コードから再現できる空配列・保存失敗と、既存ログに残っていた入力時のレイアウト警告を対象に修正した。

## 自動テスト

- `Tests/Stability/LayoutAndStorageTests.swift`: 空配列、保存失敗のロールバックと再試行、破損ファイル保護、旧データ移行、0／負数／NaN／無限大の寸法、背景描画範囲を検証。macOSでは画像コーデックのみスタブを使い、実際のLearningFlowと保存処理を実行。
- CollectionStoreとKarutaRegression: 保存・重複防止・Undo・フォルダ所属・失敗復旧・4ラウンド・連打・正誤・結果・単一カード・重複IDを検証。
- Pythonの辞書・学習パイプライン8テスト。
- iPhone 17 Pro / iOS 26.5: 日本語かな入力、背景タップ、作成→保存→Undo、AI入口、チュートリアル、ゲーム連続再生→結果、音声試聴・速度・日英切替、保存失敗時の入力保持。
- 小画面375×667pt / 最大アクセシビリティ文字サイズ: Discover、Collection、フォルダ、ことば入力、意味入力、AI、音声、ゲーム、結果の9画面を撮影して確認。スクロール画面は下の操作へスクロールして利用する。

入力時の `Invalid frame dimension` は修正前ログで3件。補助ツールバーの削除後に実行した7件のUIテストでは0件。`Unable to simultaneously satisfy constraints` も同ログに0件。OSのWebCore/WebKitアクセシビリティ重複クラス警告はシミュレーター側の出力として区別する。

小画面・最大文字サイズへ通常画面用のキーボード操作スクリプトを流用した最初の実行では2件失敗。失敗画像ではAppleの「Quickly Change… / Continue」という初回キーボード案内がキーを覆っていた。案内を閉じ、背景タップ先を常に表示される手順表示へ変更。再実行は日本語かな入力・背景タップの2件とも成功した（`/tmp/SnaptaStabilityKeyboardSmall.xcresult`）。最初の失敗は合格扱いにしない。

最終アプリソースの通常サイズUIテストは7件成功。小画面の9画面確認・音声設定操作・保存失敗確認も成功。Debug・Release両ビルド成功。ビルドのAppIntentsメタデータ省略警告は、AppIntentsへの依存がないことによる出力。

速度表示の比較: [修正前](stability-2026-12-12/speech-before.png) / [修正後](stability-2026-12-12/speech-after.png)。同じ小画面・最大文字サイズで撮影。値はテスト操作により異なるが、修正後は数値全体が一行に収まる。

## データ・デザイン

以前の文字削減時の保護ハッシュと比較し、変更は意図した `LearningFlow`、`KarutaGame`、`KarutaEntry` の3ファイルのみ。`KarutaEntry` はUIKitの条件付きimportだけで、保存スキーマは同一。3万語SQLite、辞書原文、ML・音声サービス、CollectionStoreは同一ハッシュ。色・フォント・カードデザインは維持。

以前の `verify_copy_integrity.py` は「文字変更のみ」の履歴監査なので、今回の意図したモデル修正と背景描画保護を含む状態ではそのまま合格しない。過去の基準ハッシュは更新していない。

## 再実行

```sh
xcrun swiftc -target arm64-apple-macos14.0 -DDEBUG \
  Snapta/Design/LayoutMetrics.swift Snapta/Models/DictionaryWord.swift \
  Snapta/Models/KarutaEntry.swift Snapta/Models/DailyProgressManager.swift \
  Snapta/Models/LearningFlow.swift Snapta/Models/KarutaGame.swift \
  Tests/Stability/LayoutAndStorageTests.swift -o /tmp/snapta-stability-tests
/tmp/snapta-stability-tests
```

UI検証用プロジェクトは `Tools/UI/make_test_project.py` で生成。スクリーンショットとxcresultはこの確認時の `/tmp/SnaptaStability*` に保存。
