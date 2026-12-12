import SwiftUI
import AVFoundation

struct SpeechSettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var preferences = SpeechPreferences.shared
    @StateObject private var speech = JapaneseSpeechService()
    private let original: KarutaEntry
    @State private var sample: KarutaEntry
    @State private var language: String
    @State private var mode = 0
    @State private var voices: [SpeechVoiceOption] = []
    @State private var previewTask: Task<Void, Never>?
    @State private var lookupTask: Task<Void, Never>?
    @State private var message: String?
    init(entry: KarutaEntry) {
        original = entry; _sample = State(initialValue: entry)
        _language = State(initialValue: SpeechPolicy.baseLanguage(entry.dictionaryEntry?.language ?? SpeechPolicy.language(for: entry.word, fallback: "ja")))
    }
    var body: some View {
        NavigationStack {
            JapaneseBackground {
                ScrollView {
                    VStack(spacing: 24) {
                        ScreenHeader(title: "音声")
                        PaperPanel {
                            VStack(spacing: 16) {
                                Picker("言語", selection: $language) { Text("日本語").tag("ja"); Text("英語").tag("en") }.pickerStyle(.segmented).frame(minHeight: 44).accessibilityIdentifier("speech.language")
                                HStack {
                                    Image(systemName: "tortoise").dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
                                    Spacer()
                                    Text(preferences.rateScale.formatted(.percent.precision(.fractionLength(1)))).fixedSize(horizontal: true, vertical: false)
                                    Spacer()
                                    Image(systemName: "hare").dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
                                }
                                Slider(value: $preferences.rateScale, in: 0.75...1.15, step: 0.025).frame(minHeight: 44).accessibilityLabel("読み上げ速度").accessibilityIdentifier("speech.rate")
                            }
                        }
                        PaperPanel {
                            VStack(spacing: 16) {
                                TextField("試す言葉", text: $sample.word).textFieldStyle(.roundedBorder).frame(minHeight: 44).accessibilityLabel("比較する言葉")
                                    .onSubmit { lookupSample() }
                                Picker("試聴", selection: $mode) { Text("単語").tag(0); Text("意味").tag(1) }.pickerStyle(.segmented).frame(minHeight: 44)
                                if mode == 1 { Text(sample.meaningText.isEmpty ? "意味なし" : sample.meaningText).font(.body) }
                                HStack(spacing: 16) {
                                    Button { preview(before: false) } label: { Label("聞く", systemImage: "speaker.wave.2").frame(minHeight: 44) }
                                    if speech.isSpeaking { IconAction("停止", systemImage: "stop.fill") { stop() } }
                                }.buttonStyle(.bordered)
                                Color.clear.frame(height: 1).accessibilityElement().accessibilityLabel(speech.isSpeaking ? "再生中" : "停止中").accessibilityIdentifier("speech.state").accessibilityValue(ProcessInfo.processInfo.environment["SNAPTA_UI_TESTING"] == "1" ? String(speech.completedPlaybackCount) : "")
                                if let message { Text(message).font(.caption).foregroundStyle(SnaptaTheme.vermilion) }
                            }
                        }
                        DisclosureGroup("もっと") {
                            VStack(alignment: .leading, spacing: 12) {
                                Picker("声", selection: Binding(get: {
                                    let id = preferences.preferredID(for: language) ?? ""
                                    return voices.contains { $0.id == id && SpeechPolicy.baseLanguage($0.language) == language } ? id : ""
                                }, set: { preferences.setVoice($0, language: language) })) {
                                    Text("自動").tag("")
                                    ForEach(SpeechPolicy.sortedVoices(voices, language: SpeechPolicy.locale(for: language))) { voice in
                                        Text(voice.name + " · " + voice.qualityTitle).tag(voice.id)
                                    }
                                }.frame(minHeight: 44)
                                    Button { preview(before: true) } label: { Label("変更前", systemImage: "speaker.wave.1").frame(minHeight: 44) }
                                Text("確認済みの読みがない語は、Apple音声で表記から読み上げます。入力した読みは辞書の確認済み情報とは区別します。")
                                Text("高品質の声がない場合は標準の声を使います。端末の設定で追加した声も自動で確認します。")
                                Toggle("自然な間（試験）", isOn: $preferences.useSSML).frame(minHeight: 44)
                                Text("SSMLの発話は試聴で比較してください。利用できない場合は通常の読み上げになります。")
                                if !speech.selectedVoiceName.isEmpty { Text("声: " + speech.selectedVoiceName) }
                                if !speech.pronunciationStatus.isEmpty { Text(speech.pronunciationStatus) }
                                if let milliseconds = speech.lastStartLatencyMilliseconds {
                                    Text((speech.lastUsedCache ? "再生要求まで: " : "開始通知まで: ") + milliseconds.formatted(.number.precision(.fractionLength(0))) + "ms")
                                    Text("スピーカーから聞こえるまでの実測値ではありません。")
                                }
                            }.font(.body).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                        }.frame(minHeight: 44)
                    }.padding(20).frame(maxWidth: SnaptaSpacing.maxContentWidth).frame(maxWidth: .infinity)
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { IconAction("閉じる", systemImage: "xmark") { stop(); dismiss() } } }
            .onAppear { voices = SpeechPolicy.availableVoices() }
            .onReceive(NotificationCenter.default.publisher(for: AVSpeechSynthesizer.availableVoicesDidChangeNotification)) { _ in voices = SpeechPolicy.availableVoices() }
            .onChange(of: language) { _, value in
                stop()
                if value == SpeechPolicy.baseLanguage(original.dictionaryEntry?.language ?? SpeechPolicy.language(for: original.word, fallback: "ja")) { sample = original }
                else { sample = KarutaEntry(word: value == "en" ? "reflection" : "反射", reading: "", imageTitle: "", symbol: "", meaning: value == "en" ? "Light bounces off a surface." : "光がものに当たって、はね返ること。") }
            }
            .onChange(of: mode) { _, _ in stop() }
            .onChange(of: preferences.rateScale) { _, _ in stop() }
            .onChange(of: preferences.japaneseVoiceID) { _, _ in stop() }
            .onChange(of: preferences.englishVoiceID) { _, _ in stop() }
            .onChange(of: preferences.useSSML) { _, _ in stop() }
            .onChange(of: sample.word) { _, _ in stop(); lookupSample() }
            .onDisappear { stop(); lookupTask?.cancel() }
        }.tint(SnaptaTheme.indigo)
    }
    private func lookupSample() {
        lookupTask?.cancel(); let word = sample.word; let language = language
        lookupTask = Task {
            let match = try? await PronunciationRepository.shared.evidence(word: word, dictionaryID: nil, language: language)
            guard !Task.isCancelled, sample.word == word else { return }
            if let match {
                sample.reading = match.reading ?? ""; sample.meaning = match.definition ?? word
                if word != original.word { sample.dictionaryEntry = nil; sample.isUserCreated = false }
            } else if word != original.word { sample.reading = ""; sample.meaning = word == "reflection" && language == "en" ? "Light bounces off a surface." : ""; sample.imageTitle = ""; sample.dictionaryEntry = nil; sample.isUserCreated = false }
        }
    }
    private func preview(before: Bool) {
        stop(); message = nil
        previewTask = Task {
            await lookupTask?.value
            guard !Task.isCancelled else { return }
            let entry = sample
            let finished = await speech.compare(entry, mode: mode == 0 ? .word : .explanation, before: before, language: language)
            if !Task.isCancelled && !finished { message = "再生できませんでした" }
        }
    }
    private func stop() { previewTask?.cancel(); previewTask = nil; speech.stop() }
}
