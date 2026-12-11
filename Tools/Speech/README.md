# Apple音声の改善・比較記録

## 実装

- AVSpeechSynthesizerのみで合成。外部TTS API・外部モデル・音声アップロードなし。
- `speechVoices()`から対象言語のApple音声を列挙し、Premium → Enhanced → Defaultで選ぶ。特定の声IDはコードに固定しない。同品質では対象地域・端末の標準声を優先。ユーザーが設定画面で明示的に選んだ声はその設定を優先し、削除済みなら自動選択へ戻る。
- Novelty/Personal VoiceとApple以外の識別子は自動候補に含めない。Personal Voiceの権限要求も追加しない。
- 日本語と英語を切り替える。ゲームの問題は引き続き「意味」であり、答えの単語に置き換えない。意味の実テキストをNatural Languageで判別し、辞書の言語と違う日本語説明も日本語で読む。
- 初期値は`AVSpeechUtteranceDefaultSpeechRate × 0.875`、pitch 1.0、volume 1.0。速度は75〜115%で試せる。これはAPI係数であり実発話速度の線形な倍率ではない。アプリの声・速度を適用し、画面自体のVoiceOver操作は維持する。
- 音声設定は「見つける」のフィルターメニューと「コレクション」の三点メニューから開く。声・速度・同じ単語/意味での変更前と現在の試聴を用意。ゲーム中の設定変更による回答時間への影響を避け、ゲーム盤には設定ボタンを追加しない。

## 読みとIPA

既存の30,000語SQLiteを**読み取り専用**で、辞書ID/旧IDのaliasまたは正規化した語から1件検索する。カードのデータや辞書本体を書き換えない。

確認済みの読みは`readingStatus="verified"`、IPAは`ipaStatus="verified"`という**読み専用の根拠**がある場合だけ使用する。`sourceStatus="verified"`やユーザーの内容確認日時を、読み・アクセントの確認と混同しない。語が編集されて元の辞書と一致しない場合や言語が違う場合も採用しない。

現在の3万語にはこの読み専用の確認状態・IPAがないため、読みを検証済みに昇格させない。確認済みの読みがない辞書カードは、語の表記をApple音声で自動読みする。ユーザーが自分で作った辞書未関連カードの読みは「入力した読み（辞書未確認）」として区別する。現在の読みやアクセントが正しいと断定する表示は追加しない。

確認済みIPAが将来提供された場合は、語の範囲に`AVSpeechSynthesisIPANotationAttribute`を付ける。今回は実データにIPAを捏造して入れない。テスト用の確認マーカーは合成fixtureに限り、製品辞書には含めない。

## 再生・音量・キャッシュ

- 再生要求をIDで管理し、古い完了/取消通知は現在の再生に影響させない。ゲームと試聴の音声所有者は一つに限定し、新しい要求は前の発話を停止して開始する。
- AVSpeechSynthesizerの最初の発話は直接ストリーム再生する。キャッシュ生成を待たない。カルタ入口とゲームで最大4問を先読みし、完了した発話も次の再試聴向けにキャッシュする。
- `write(_:toBufferCallback:)`でCAFを作り、すべてのPCMバッファを書き込む。キャッシュに60msの先頭無音を付け、元の末尾を切らない。直接発話には短い前後の余白を設定。再生完了通知の後も150msは音声ルートを保持してから解放する。
- 読み上げ中のiOS AudioSessionは`.playback / .spokenAudio / .duckOthers`。他アプリの音楽を下げ、終わったら元のセッション設定へ戻す。アプリ内の効果音は共通Coordinatorへ登録し、基準音量の18%へ下げてから復元する。現在のSnaptaにはBGM実装がないため、新規BGMは追加していない。将来のBGMも同じregister APIを使う。
- 割り込み・ヘッドホン切断・画面終了・キャンセルでは停止する。開始通知前のタイムアウトや音声側の失敗では標準声への再試行/既存の文字表示へフォールバック。開始後に固定時間で切らない。
- キャッシュは端末内Cachesに最大12件/12MiB。キーはテキスト・言語・声ID・品質・速度・IPA・SSML・OS・PCM形式。声や速度が変わった音声を取り違えない。ユーザーのカード/写真の保存ファイルは別で、変更しない。
- 冷えた音声モデルの初回ロード時間はOS・声・端末に依存する。「すべての初回発話が即時」とは保証しない。設定の開始時間表示はAPI通知/再生要求までで、物理的にスピーカーから聞こえる遅延ではない。

## SSML

利用できるOSでは`AVSpeechUtterance(ssmlRepresentation:)`を試せる。初期状態では無効。改行に短い間を入れ、速度はSSMLの`prosody`へ指定する。SSML発話では通常の`utterance.rate`だけでは速度が適用されないため、マークアップにも係数を入れる。ユーザーの文字列はXMLエスケープし、解析不能なら通常発話へ戻す。IPAを指定した語はattributed utteranceを優先する。

今回のMacではSSMLの解析とWAV生成が成功した。ただし、自然な間・抑揚・発音を耳で評価した結果ではなく、初期有効化の根拠にはしない。

## 比較サンプル

`samples/`に同じ語・同じ意味のbefore/after、速度範囲、SSMLを保存。`comparison.json`が条件、`pcm-analysis.json`がPCM検査。

| 対象 | 変更前 | 現在 |
| --- | --- | --- |
| 朝露 | 旧保存読み「あさつゆ」、日本語標準声、係数90% | 未確認の読みを確定せず表記「朝露」、日本語標準声、係数87.5% |
| 反射の意味 | 同じ意味、日本語標準声、係数100% | 同じ意味、日本語標準声、係数87.5% |
| reflection | 旧処理と同じ日本語声、係数90% | 英語声、係数87.5% |

変更前は旧処理の**声・入力・速度・余白**の再現であり、旧アプリの全AudioSession状態の再現ではない。WAV合成時間やファイル長を、実機の発音/明瞭さ/抑揚や出力遅延の改善値とは扱わない。

2026-12-11のホストMacでは、日本語は端末標準のKyoko、英語はSamanthaが選ばれ、いずれもDefault品質だった。Premium/Enhancedの実音声の品質比較はしていない。品質の優先順と未導入時の選択は自動テストで確認。

日本語の同じ意味は、今回の声では75/85/87.5/90%の設定で約3.683秒となり、115%では約2.481秒だった。85〜90%の細かい違いが聞き分けられる/線形に変化するとは主張しない。初期87.5%は検証開始用の中間値であり、最適値と認定したものではない。

PCM検査は11ファイルで実施し、無音でないこと・フレーム数・過大入力のクリップ数を確認。現在版の先頭には約60msの無音を確認。すべての元バッファを保持し、ゼロクリップだった。これは語末の発音や抑揚が正しいことの証明ではない。

## 再実行

リポジトリのルートで、macOS 14以降とXcodeのAppleフレームワークを使用する。Apple音声が端末に必要。スピーカーの自動再生はせず、比較用ファイルへ書き出す。

```sh
xcrun swiftc -target arm64-apple-macos14.0 \
  Snapta/Services/SpeechPolicy.swift Snapta/Services/SpeechAudioCache.swift \
  Tools/Speech/render_comparison.swift -o /tmp/snapta-speech-render
/tmp/snapta-speech-render /tmp/snapta-speech-comparison
python3 Tools/Speech/analyze_comparison.py /tmp/snapta-speech-comparison

xcrun swiftc -target arm64-apple-macos14.0 \
  Snapta/Models/DictionaryWord.swift Snapta/Services/SpeechPolicy.swift \
  Snapta/Services/SpeechPreferences.swift Snapta/Services/PronunciationRepository.swift \
  Snapta/Services/SpeechAudioCache.swift Snapta/Services/SpeechAudioCoordinator.swift \
  Snapta/Services/JapaneseSpeechService.swift Tests/Speech/SpeechPolicyTests.swift \
  -o /tmp/snapta-speech-tests
/tmp/snapta-speech-tests
```

テストは品質順、標準声へのフォールバック、日英、設定の永続化、確認済み読み/IPAの分離、SQLite/旧ID、SSMLエスケープ、キャッシュキー、効果音の減衰/復元、所有者交代、キャンセルを検証する。ゲーム/Collection/生成/辞書の既存回帰テストも実施する。モデル、カード保存スキーマ、ゲームの出題・回答ルールを変更しない。

## 検証の範囲

iPhoneは当初利用不可と表示され、その後ユーザーから「今回は実機検証なし」の指示があったため実機検証を除外。iPhoneでの発音、明瞭さ、抑揚、冷間開始、Bluetooth/AirPlay、BGM混在時の実出力、割り込みの実機動作は未確認。Macのファイル合成・PCM検査・設定/制御の自動テストを、iPhoneでの試聴結果とは扱わない。

## Apple一次資料

- [音声の品質](https://developer.apple.com/documentation/avfaudio/avspeechsynthesisvoicequality)
- [AVSpeechSynthesizer](https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer/)
- [読み上げ速度](https://developer.apple.com/documentation/avfaudio/avspeechutterance/rate)
- [IPA指定](https://developer.apple.com/documentation/AVFAudio/AVSpeechSynthesisIPANotationAttribute)
- [SSML](https://developer.apple.com/documentation/avfaudio/avspeechutterance/init%28ssmlrepresentation%3A%29-8zam9)
- [音声バッファ書き出し](https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer/write%28_%3Atobuffercallback%3A%29)
- [他の音声の減衰](https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/duckothers)

## 追加のシミュレーター検証

小学校高学年向けUI変更時にiPhone 17 Pro／iOS 26.5で試聴・速度変更・日英切替・再生完了をXCTestで確認。ゲームの連続再生も確認し、シミュレーターが生成したCAFをAppleのafconvertでWAVへ変換してPCMを点検した。記録と限界は [UI検証レポート](../../docs/ui-review/children-10-12.md) を参照。実機の発音・抑揚の評価とは区別する。
