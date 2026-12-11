import AVFoundation
import Combine

enum JapaneseSpeechMode { case word, explanation }

/// Compatibility name retained for existing views. Supports Japanese and English using Apple voices only.
@MainActor final class JapaneseSpeechService: ObservableObject {
    private let synthesizer = AVSpeechSynthesizer()
    private let preferences: SpeechPreferences
    private let pronunciations: PronunciationRepository
    private var activeUtterance: AVSpeechUtterance?
    private var player: AVAudioPlayer?
    private var currentPlan: SpeechPlan?
    private var retriedDefault = false
    private var activeID: UUID?
    private var continuation: CheckedContinuation<Bool, Never>?
    private var watchdog: Task<Void, Never>?
    private var requestedAt: ContinuousClock.Instant?
    @Published private(set) var isSpeaking = false
    @Published private(set) var completedPlaybackCount = 0
    @Published private(set) var selectedVoiceName = ""
    @Published private(set) var pronunciationStatus = ""
    @Published private(set) var lastStartLatencyMilliseconds: Double?
    @Published private(set) var lastUsedCache = false

    init(preferences: SpeechPreferences? = nil, pronunciations: PronunciationRepository = .shared) {
        self.preferences = preferences ?? .shared; self.pronunciations = pronunciations
        synthesizer.delegate = delegate
        #if os(iOS)
        synthesizer.usesApplicationAudioSession = true
        #endif
        // Resolve inventory before a tap without emitting a warm-up sound or activating ducking.
        _ = SpeechPolicy.availableVoices()
    }
    private lazy var delegate = SpeechDelegate(started: { [weak self] utterance in
        guard let self, utterance === activeUtterance else { return }; recordStart()
    }, completed: { [weak self] utterance, finished in
        guard let self, utterance === activeUtterance else { return }
        if !finished && retryDefaultVoice() { return }; finish(finished)
    })
    private lazy var playerDelegate = SpeechPlayerDelegate { [weak self] player, finished in
        guard let self, player === self.player else { return }; finish(finished)
    }

    func speakWord(_ entry: KarutaEntry, language: String? = nil) async -> Bool {
        let id = beginRequest()
        let plan = await wordPlan(entry, language: language, requestID: id)
        guard activeID == id, !Task.isCancelled else { cancel(id); return false }
        return await play(plan, id: id)
    }
    func speakMeaning(_ entry: KarutaEntry) async -> Bool {
        await speakText(entry.meaningText, language: SpeechPolicy.language(for: entry.meaningText, fallback: entry.dictionaryEntry?.language))
    }
    func speakText(_ text: String, mode: JapaneseSpeechMode = .explanation, language: String? = nil) async -> Bool {
        let id = beginRequest()
        pronunciationStatus = "文章の読み・アクセントは自動"
        let locale = language.map(SpeechPolicy.locale(for:)) ?? SpeechPolicy.language(for: text, fallback: nil)
        return await play(makePlan(text: text, language: locale), id: id)
    }
    /// Same entry/mode for both previews. The old path deliberately reproduces the former voice and speed.
    func compare(_ entry: KarutaEntry, mode: JapaneseSpeechMode, before: Bool, language: String) async -> Bool {
        if !before { return mode == .word ? await speakWord(entry, language: language) : await speakText(entry.meaningText, language: language) }
        let id = beginRequest()
        let text = mode == .word ? Self.legacySpeechText(for: entry) : entry.meaningText
        guard let voice = AVSpeechSynthesisVoice(language: "ja-JP"), voice.identifier.hasPrefix("com.apple.") else { finish(false); return false }
        pronunciationStatus = "旧設定（比較用）"; selectedVoiceName = voice.name
        return await play(SpeechPlan(text: text, language: "ja-JP", voiceID: voice.identifier, rateScale: mode == .word ? 0.9 : 1, isBaseline: true, voiceQuality: Int(voice.quality.rawValue)), id: id)
    }
    /// Render at most the game's four prompts, off the audible path. Opening a game never waits for this.
    func prefetchMeanings(_ entries: [KarutaEntry]) async {
        var plans: [SpeechPlan] = []
        for entry in entries.prefix(4) {
            guard !Task.isCancelled else { return }
            let language = SpeechPolicy.language(for: entry.meaningText, fallback: entry.dictionaryEntry?.language)
            if let plan = makePlan(text: entry.meaningText, language: language, updateDisplay: false) { plans.append(plan) }
        }
        await SpeechAudioCache.shared.prefetch(plans)
    }
    func stop() {
        activeID = nil; activeUtterance = nil; currentPlan = nil; watchdog?.cancel(); watchdog = nil
        player?.stop(); player = nil
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false; SpeechAudioCoordinator.shared.end(self)
        let pending = continuation; continuation = nil; pending?.resume(returning: false)
    }
    private func beginRequest() -> UUID {
        stop(); let id = UUID(); activeID = id; requestedAt = .now
        SpeechAudioCoordinator.shared.claim(self)
        lastStartLatencyMilliseconds = nil; lastUsedCache = false
        pronunciationStatus = ""; selectedVoiceName = ""
        return id
    }
    private func wordPlan(_ entry: KarutaEntry, language: String?, requestID: UUID) async -> SpeechPlan? {
        let language = SpeechPolicy.locale(for: language ?? entry.dictionaryEntry?.language ?? SpeechPolicy.language(for: entry.word, fallback: "ja"))
        let evidence = try? await pronunciations.evidence(word: entry.word, dictionaryID: entry.dictionaryEntry?.id, language: language)
        guard !Task.isCancelled, activeID == requestID else { return nil }
        let resolution = PronunciationPolicy.resolve(word: entry.word, userReading: entry.reading, evidence: evidence,
                                                     isUserCreated: entry.isUserCreated, hasDictionaryEntry: entry.dictionaryEntry != nil)
        pronunciationStatus = resolution.status
        return makePlan(text: resolution.text, language: language, ipa: resolution.ipa)
    }

    private func makePlan(text: String, language: String, ipa: String? = nil, updateDisplay: Bool = true) -> SpeechPlan? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let voices = SpeechPolicy.availableVoices()
        let choice = SpeechPolicy.select(voices, language: language, preferredID: preferences.preferredID(for: language))
        let voice = choice.flatMap { AVSpeechSynthesisVoice(identifier: $0.id) } ?? AVSpeechSynthesisVoice(language: language)
        guard let voice, voice.identifier.hasPrefix("com.apple."), SpeechPolicy.baseLanguage(voice.language) == SpeechPolicy.baseLanguage(language) else { return nil }
        if updateDisplay { selectedVoiceName = voice.name }
        return SpeechPlan(text: text, language: language, voiceID: voice.identifier, rateScale: SpeechPolicy.validScale(preferences.rateScale), ipa: ipa, useSSML: preferences.useSSML, voiceQuality: Int(voice.quality.rawValue))
    }
    private func play(_ plan: SpeechPlan?, id: UUID) async -> Bool {
        guard activeID == id, !Task.isCancelled, let plan else { cancel(id); return false }
        do { try SpeechAudioCoordinator.shared.begin(self) } catch { finish(false); return false }
        isSpeaking = true; currentPlan = plan; retriedDefault = false
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard activeID == id, !Task.isCancelled else { continuation.resume(returning: false); cancel(id); return }
                self.continuation = continuation
                armStartupWatchdog(id)
                if let cached = SpeechAudioCache.shared.cachedURL(for: plan) {
                    if let audio = try? AVAudioPlayer(contentsOf: cached) {
                        player = audio; audio.delegate = playerDelegate; audio.prepareToPlay()
                        if audio.play() { lastUsedCache = true; recordStart(); return }
                        player = nil
                    }
                    SpeechAudioCache.shared.invalidate(plan)
                }
                let utterance = plan.utterance(); activeUtterance = utterance
                synthesizer.speak(utterance)
            }
        } onCancel: { [weak self] in Task { @MainActor in self?.cancel(id) } }
    }
    private func armStartupWatchdog(_ id: UUID) {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(20)) } catch { return }
            guard let self, activeID == id else { return }
            if !retryDefaultVoice() { stop() }
        }
    }
    private func retryDefaultVoice() -> Bool {
        guard let plan = currentPlan, activeID != nil, !retriedDefault, !plan.isBaseline else { return false }
        let defaults = SpeechPolicy.sortedVoices(SpeechPolicy.availableVoices(), language: plan.language).filter { $0.quality == 1 }
        guard let voice = defaults.first, voice.id != plan.voiceID || plan.useSSML else { return false }
        retriedDefault = true
        var fallback = plan; fallback.voiceID = voice.id; fallback.voiceQuality = voice.quality; fallback.useSSML = false
        currentPlan = fallback; selectedVoiceName = voice.name; lastUsedCache = false
        activeUtterance = nil; synthesizer.stopSpeaking(at: .immediate)
        let utterance = fallback.utterance(); activeUtterance = utterance
        if let id = activeID { armStartupWatchdog(id) }
        synthesizer.speak(utterance)
        return true
    }
    private func recordStart() {
        watchdog?.cancel(); watchdog = nil
        guard let requestedAt else { return }
        let duration = requestedAt.duration(to: .now)
        lastStartLatencyMilliseconds = Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }
    private func finish(_ finished: Bool) {
        guard activeID != nil else { return }
        if finished { completedPlaybackCount += 1 }
        let completedPlan = currentPlan
        activeID = nil; activeUtterance = nil; currentPlan = nil; player = nil; watchdog?.cancel(); watchdog = nil
        isSpeaking = false; SpeechAudioCoordinator.shared.end(self)
        let pending = continuation; continuation = nil; pending?.resume(returning: finished)
        if finished, let completedPlan, SpeechAudioCache.shared.cachedURL(for: completedPlan) == nil {
            Task { await SpeechAudioCache.shared.prefetch([completedPlan]) }
        }
    }
    private func cancel(_ id: UUID) { if activeID == id { stop() } }
    static func legacySpeechText(for entry: KarutaEntry) -> String { entry.reading.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? entry.word : entry.reading }
}

private final class SpeechDelegate: NSObject, AVSpeechSynthesizerDelegate {
    let started: @MainActor (AVSpeechUtterance) -> Void
    let completed: @MainActor (AVSpeechUtterance, Bool) -> Void
    init(started: @escaping @MainActor (AVSpeechUtterance) -> Void, completed: @escaping @MainActor (AVSpeechUtterance, Bool) -> Void) { self.started = started; self.completed = completed }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) { Task { @MainActor in started(utterance) } }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { Task { @MainActor in completed(utterance, true) } }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { Task { @MainActor in completed(utterance, false) } }
}
private final class SpeechPlayerDelegate: NSObject, AVAudioPlayerDelegate {
    let completed: @MainActor (AVAudioPlayer, Bool) -> Void
    init(completed: @escaping @MainActor (AVAudioPlayer, Bool) -> Void) { self.completed = completed }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in completed(player, flag) } }
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) { Task { @MainActor in completed(player, false) } }
}
