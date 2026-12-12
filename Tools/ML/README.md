# Snaptaの辞書・オンデバイス推論

## 今回動作する範囲

- 提供された3万件を原文のまま`Tools/ML/data`へ保持。アプリには事前構築した読み取り専用SQLite辞書を同梱。元20語も参照できる。分類器の学習データは従来の20件のままで、取り込み語の仮分類を正解ラベルとして学習しない。
- テーマ、写真（Vision分類・OCR）、既存フォルダから収録語だけを決定的に選択。枚数不足・未対応言語は結果を減らす。翻訳や架空語で補完しない。
- Model AはCreate MLの最大エントロピー分類器を実際に学習し、`SnaptaCategory.mlmodel`を同梱。学習9件・検証5件・独立テスト6件。今回の独立テストは3/6正解。小標本の参考モデルであり、正確性の保証や画像判定には使わない。
- Model Bは対応する端末の`NLEmbedding.sentenceEmbedding`を利用。全文索引で絞った候補だけを再順位付けし、候補ベクトルをモデルの言語・リビジョン・辞書SHA256ごとに最大1024語キャッシュ。日本語モデルがOSにない場合は語句検索と明示する。今回のmacOSホストは日本語sentence/word embeddingとも利用不可。
- 多言語Model BとSigLIP2 Model Cには実際のCore ML呼び出しアダプターと取得・変換スクリプトを用意。**大容量重みは同梱しておらず、その意味検索／マルチモーダル照合は未導入**。変換・量子化・iOS上の一致検証も未実施。
- Model C未導入時はVisionラベルとOCRを検索の手がかりにする。画像と日本語の意味が一致したと断定せず、自動で写真を埋めない。判定不能／低関連でもユーザーが画像を選べる。
- ローカルの利用許可済み画像、公式カード、再利用許可のある保存カードから候補を用意。公開カード候補の追加取得は「通信あり」の操作時だけ。外部の画像DBは接続・権利確認済み素材がないため未接続。辞書の空の`imageCandidates`から画像を捏造しない。
- Model Dは端末内の保存、スキップ、閲覧、フォルダ追加、ゲーム正誤をカテゴリー別の重みに集約。関連性で候補を絞った後に小さな重みとして加算し、興味だけで無関係な語を混ぜない。

## データ契約と保存

`DictionaryWord`はid/word以外をOptionalとして読み込み、source/license/imageCandidatesは文字列・オブジェクト・配列を保持できる。元辞書とカードの編集内容は分けて保持する。生成時のテーマ・検索方法と、再利用時の原作者・元カード・許可もカードに残す。難易度1を初級、2を中級、3以上を上級に対応づける。設定なしではすべての難易度を対象とする。

`KarutaEntry`にOptionalのdictionaryEntry/creationMethod/imageAssessment/contentReviewedAt/discoveredAt/publicationConsentAtを追加。旧JSONもそのままデコード可能。AIで選択した元の作成方法と、自分で写真を追加した日時を両方保持する。表示語の正規化と辞書IDで重複選択・保存を防止する。

既存Collectionの原子的保存を使い、新規フォルダと完成・未完成カードを一回で保存。通常の写真かるたへ渡す際は画像なしを除外し、画像あり2枚以上で開始。ユーザーの写真をサーバーへ送る処理は追加しない。Vision・Core ML・キャッシュは端末内で処理する。ユーザーが選んだ写真は別actorで長辺1600pxへ縮小・再符号化し、処理負荷と保存容量を抑える。

## 分類器の再学習

リポジトリのルートで実行する。Create MLはmacOS/Xcodeを使用する。

```sh
python3 Tools/ML/prepare_dataset.py \
  --seed Snapta/Resources/snapta_coreml_seed.json \
  --training Tools/ML/snapta_category_training.json \
  --out Tools/ML/prepared
xcrun swift Tools/ML/train_category.swift \
  Tools/ML/prepared Snapta/Resources/SnaptaCategory.mlmodel
```

PythonでNFKC正規化、重複・矛盾チェック、同一見出し／近似テキストの連結グループを作成し、グループごとにtrain/validation/testへ分ける。語単位で重なるサンプルは分割しない。類似の別表記は辞書整備時にもグループIDの監査が必要。6カテゴリーのうち地学は2件しかなく検証集合に地学を確保できない。データ量の制約は`split-report.json`と`category-evaluation.txt`に記録する。

出典を確認した独立例を各分類で十分に追加し、未知のテーマ・意味の言い換えで再評価するまではモデルを参考扱いにする。学習精度100%を製品精度として報告しない。Xcodeがmlmodelをコンパイルし、Swiftの`NLModel.predictedLabelHypotheses`から呼び出す。

## Model B：OS文章埋め込み

3万語の全ベクトルを生成時に計算・JSONデコードする処理を廃止し、全文索引で候補を最大384語に絞ってから再順位付けする。対応OSの候補ベクトルは遅延計算し、最大1024語のメモリキャッシュに保持する。未対応言語では語句検索と表示する。旧`precompute_embeddings.swift`は開発用エクスポートとして残すが、そのJSONは現在のランタイムでは読み込まない。

## Model B：多言語SentenceTransformerの取得・変換

標準ライブラリだけの分類パイプラインとは分離した環境を使う。この操作は重みのダウンロードが必要で、アプリからは行わない。

```sh
python3 -m venv Tools/ML/.venv
Tools/ML/.venv/bin/pip install -r Tools/ML/requirements.txt
Tools/ML/.venv/bin/python Tools/ML/export_text_model.py \
  --seed /tmp/snapta-active-dictionary.json \
  --revision <確認した40文字のモデルコミットSHA> \
  --out /tmp/snapta-text-model
```

既定モデルは`sentence-transformers/distiluse-base-multilingual-cased-v2`（Apache-2.0、50言語、512次元）。取得元のライセンス・NOTICEをモデルと共に配布する。`trust_remote_code=False`、コミット固定。Swift側のWordPiece処理は書き出したtokenizerの日本語・英語・句読点・アクセント等のfixturesに一致しないとモデルを無効にする。

フルSentenceTransformer（pooling/projectionを含む）をCore MLへ変換し、同じモデルで辞書ベクトルを事前計算する。Float16変換前後のコサイン一致をfixturesで検査し、0.99未満なら配布しない。iOS端末でもtokenizer、ベクトル、検索のRecall@Kと遅延・メモリを確認する。

検証後に`SnaptaTextEmbedding.mlpackage`と`text-embedding.json`を`Snapta/Resources`へ追加する。Xcodeがモデルをコンパイルし、アプリが自動検出する。モデル内の`user_defined_metadata["snapta.modelID"]`とベクトルのモデルIDも照合する。

## Model C：互換性のある画像・テキストモデル

CLIPの英語テキストと別の日本語埋め込みを混ぜない。ここでは多言語対応の単一SigLIP2チェックポイントを使用する。

```sh
Tools/ML/.venv/bin/python Tools/ML/export_multimodal.py \
  --seed /tmp/snapta-active-dictionary.json \
  --revision <確認したgoogle/siglip2-base-patch16-224のコミットSHA> \
  --validation-pairs /path/to/licensed-pairs.json \
  --out /tmp/snapta-multimodal
```

実画像ペアは`[{"image":"images/example.jpg","wordID":"ja_00003","label":true,"split":"calibration","group":"tree-001"}]`。正例・負例、複数の語・撮影条件を用意し、同じ写真・被写体・加工バリエーションは同じgroupにする。検証画像の権利と本人の利用許可を確認する。写真パスはペアJSONからの相対パス。JSONのテキストだけで画像認識を学習しない。

画像の中央正方形クロップ・RGB・[0,1]スケール、モデル内部のmean/std、テキスト側のvisualFeatures/imageKeywordsを同一checkpointで揃える。Core MLへ変換した画像側と事前計算したテキスト側のモデルID・次元・辞書SHAを照合。画像の変換前後のベクトル一致も検査する。

```sh
python3 Tools/ML/calibrate_image_matching.py \
  --scores /tmp/snapta-multimodal/image-scores.json \
  --manifest /tmp/snapta-multimodal/multimodal-index.json
```

calibration/testはそれぞれ最低100ペア。groupや画像SHAの分割間重複を拒否する。highはcalibration上のprecision>=0.95かつ採用例10件以上、mediumはrecall>=0.9から選び、独立testでもhighのprecision>=0.95を要求する。これはこの製品の暫定的な検証基準で、将来の実データに応じて再評価する。基準未達なら自動設定を有効化しない。

確認後に`SnaptaSigLIPImage.mlpackage`と`multimodal-index.json`を同梱する。calibration未設定の場合は候補提示だけ、高／中の基準未達・候補なしは探してみよう。コサイン値はアプリに確率・正答率として表示しない。画像検索やライセンス判定をモデルに任せない。

## 公開と共有

ローカル保存、写真追加、採用スワイプは公開同意にならない。`publicationConsentAt`はこれらの操作では設定せず、画像・内容の編集時には消す。DiscoverはAI作成の公開行について、内容確認日時と明示公開同意日時があるものだけを表示する。ただしクライアントのフィルターは認可の代わりにならない。

**既存リポジトリには認証・認証済み投稿API・画像の公開ストレージ・審査がないため、今回アプリ内からのDiscover公開は未接続。** 公開に成功したようなUIは作らない。フォルダ／カードのテキスト共有は既存のOS共有シートを維持する。

公開実装時は認証済み所有者をサーバーで確認し、ユーザーが内容確認・公開先・画像利用条件を承認した一回の操作でのみ投稿する。Supabase等のRLSと画像公開範囲はサーバーで制御し、既定はprivateとする。`creationMethod`、元辞書の未検証状態、同意・原作者・再利用許可を保存する。今回のコードは写真を自動アップロードしない。

再利用許可のある公開カードには「別の写真で集める」を表示。コピーはローカルに保存し、元の公開カードを書き換えない。再利用不可のカードの画像をAI生成の候補として取り込まない。

## 検証

```sh
python3 -m unittest discover -s Tests/ML -p 'test_*.py'
xcrun swiftc Snapta/Models/DictionaryWord.swift \
  Snapta/Services/DictionarySearchIndex.swift \
  Snapta/Services/CoreMLTextEmbedding.swift \
  Snapta/Services/KarutaGenerationService.swift \
  Tests/ML/GenerationServiceTests.swift -o /tmp/snapta-generation-tests
/tmp/snapta-generation-tests
xcrun swiftc Snapta/Models/DictionaryWord.swift \
  Snapta/Design/LayoutMetrics.swift Snapta/Models/CollectionStore.swift Snapta/Models/KarutaGame.swift \
  Tests/CollectionStoreTests.swift Tests/KarutaRegressionTests.swift \
  -o /tmp/snapta-collection-tests
/tmp/snapta-collection-tests
xcodebuild -project Snapta.xcodeproj -scheme Snapta -sdk iphonesimulator \
  -configuration Debug -derivedDataPath /tmp/snapta-build \
  CODE_SIGNING_ALLOWED=NO build
```

生成テストは実際の辞書・分類モデル・Natural Languageを使う。画像照合は未導入を模擬し、存在しない互換モデルを使ったことにしない。保存テストは実CollectionStoreを使用し、UIKitに依存するカードだけを最小fixtureにする。

実機でのカメラ、VoiceOver、Reduce Motion、写真候補の意味的妥当性、低メモリ時、追加モデルの端末速度、公開バックエンドの統合は別途検証する。今回の追加モデルの取得・変換スクリプトは構文検証のみで、重みを使った実行は未検証。

## 3万語の取り込みと索引の更新

原本は`Tools/ML/data/snapta_dictionary_30000.json`（33,472,725 bytes）。30,000件すべての元フィールドをSQLiteのrecordsに保持する。読み候補・カテゴリー状態・公開承認・ライセンスURLもカード保存へ引き継ぐ。意味の検証、読みの補完、難易度の推測、公開承認は実施しない。

- 全30,000件: `dictionary_imported_needs_review`、`releaseApproved=false`
- 仮分類18,356件、未分類11,644件
- 読みなし5,978件、難易度未設定30,000件。難易度フィルター適用時は未設定語を除外。
- ライセンス表記は入力の`CC-BY-SA-4.0`と出典URLをそのまま保持。独立した権利確認済みとは扱わない。共有文にも出典・ライセンス・編集の有無を付加。
- 初期20語と合わせて30,020原レコード、正規化後の検索対象は30,012語。初期ID6件と取り込み内の表記差2件をaliasで引き継ぐ。既存保存ファイルは読み換え・上書きしない。保存済みカードの辞書スナップショットも維持する。

```sh
python3 Tools/ML/build_dictionary_index.py \
  --source Tools/ML/data/snapta_dictionary_30000.json \
  --legacy Snapta/Resources/snapta_coreml_seed.json \
  --output Snapta/Resources/snapta_dictionary.sqlite \
  --export-json /tmp/snapta-active-dictionary.json
```

`--export-json`はモデルの再計算時だけ必要。新しい文章／画像ベクトルはこのcanonical JSONを入力に使う。`dictionarySHA256`はこのJSONと一致する。旧20語用のベクトルは新しい辞書とSHAが一致しないため再利用しない。辞書更新時はこのコマンドを再実行し、DBとmanifestを一緒に配布する。

FTS5へUnicodeの1/2文字gramと英数字単語をあらかじめ格納する。日本語のOS分かち書きに索引を依存させず、検索時はNatural Languageでテーマの手がかりを抽出して索引を検索する。見出し・読みを意味やカテゴリーより重く評価。クエリは最大128語gram、最大4096行走査、未保存候補最大384語だけJSONデコード・再順位付けし、最終の最大30語だけ分類する。分類モデルで仮カテゴリーを書き換えない。

SQLiteは読み取り専用、ページキャッシュ2MiB、mmap上限8MiB。全辞書JSONの展開と全語の埋め込み生成・分類を行わない。原文はDB内に1回だけ格納し、検索表からIDで参照する。DBは約57MiB。原JSONはアプリのResourcesに置かず、アプリ容量の二重化を避ける。ユーザーのCollectionファイルと接続先を分離している。

```sh
xcrun swiftc -O Snapta/Models/DictionaryWord.swift \
  Snapta/Services/DictionarySearchIndex.swift Tests/ML/DictionaryIndexTests.swift \
  -o /tmp/snapta-dictionary-tests
/tmp/snapta-dictionary-tests
```

索引の初回オープン、20種類の結果キャッシュなし検索のp50/p95、ピークRSSをmacOSで計測する。

2026-12-11のホストMacでの実測（OSのファイルキャッシュは除去していない）:

| 対象 | 測定値 |
| --- | --- |
| 索引接続の新規オープン | 約3.2ms |
| 20テーマの索引検索p50 / p95 / 最大 | 約12.3 / 16.4 / 23.7ms |
| 索引テスト専用プロセスのピークRSS | 約18.7MiB |
| 「宇宙」10枚、サービス新規作成後の生成スモークテスト1回 | 約80ms |

生成スモークテストは語句索引と実際の試験分類器を使用し、日本語文章埋め込みはこのホストで未提供。これらはアプリ全体のメモリや実機全体の速度を示さない。実機でのカメラを含む総時間や、追加Core ML重みを導入した状態の速度は別途計測する。

## 一次資料

- [Apple: MLTextClassifier](https://developer.apple.com/documentation/createml/mltextclassifier)
- [Apple: NLEmbedding](https://developer.apple.com/documentation/naturallanguage/nlembedding)
- [Apple: NLModel](https://developer.apple.com/documentation/naturallanguage/nlmodel)
- [SentenceTransformers: distiluse-base-multilingual-cased-v2](https://huggingface.co/sentence-transformers/distiluse-base-multilingual-cased-v2)
- [Google: SigLIP2 model card](https://huggingface.co/google/siglip2-base-patch16-224)

- [SQLite: FTS5](https://www.sqlite.org/fts5.html)
- [SQLite: read-only connections](https://www.sqlite.org/c3ref/open.html)
