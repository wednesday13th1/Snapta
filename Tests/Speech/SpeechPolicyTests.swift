import Foundation
import AVFoundation
import SQLite3

@main struct SpeechPolicyTests {
    @MainActor static func main() async throws {
        let choices: [SpeechVoiceOption] = [
            .init(id: "default", name: "Default", language: "ja-JP", quality: 1),
            .init(id: "enhanced", name: "Enhanced", language: "ja-JP", quality: 2),
            .init(id: "premium", name: "Premium", language: "ja-JP", quality: 3),
            .init(id: "english", name: "English", language: "en-GB", quality: 3)
        ]
        precondition(SpeechPolicy.select(choices, language: "ja-JP", preferredID: nil)?.id == "premium")
        precondition(SpeechPolicy.select(Array(choices.prefix(2)), language: "ja-JP", preferredID: nil)?.id == "enhanced")
        precondition(SpeechPolicy.select(Array(choices.prefix(1)), language: "ja-JP", preferredID: nil)?.id == "default")
        precondition(SpeechPolicy.select(choices, language: "ja-JP", preferredID: "gone")?.id == "premium")
        precondition(SpeechPolicy.select(choices, language: "ja-JP", preferredID: "default")?.id == "default")
        precondition(SpeechPolicy.select(choices, language: "en-US", preferredID: "premium")?.id == "english")
        precondition(SpeechPolicy.select(choices, language: "fr-FR", preferredID: nil) == nil)
        precondition((0.85...0.9).contains(SpeechPolicy.initialRateScale))
        precondition(SpeechPolicy.validScale(.nan) == 0.875 && SpeechPolicy.validScale(-1) == 0.875)
        precondition(SpeechPolicy.baseLanguage("English") == "en" && SpeechPolicy.baseLanguage("日本語") == "ja")
        precondition(SpeechPolicy.language(for: "This is an English sentence.", fallback: "ja") == "en-US")
        precondition(SpeechPolicy.language(for: "光がものに当たって、はね返ること。", fallback: "en") == "ja-JP")
        let suite = "snapta-speech-tests-\(UUID())"; let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = SpeechPreferences(defaults: defaults)
        precondition(preferences.rateScale == 0.875)
        preferences.setVoice("chosen", language: "en-US"); preferences.rateScale = 0.9
        let loaded = SpeechPreferences(defaults: defaults)
        precondition(loaded.preferredID(for: "en") == "chosen" && loaded.preferredID(for: "ja") == nil && loaded.rateScale == 0.9)

        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("snapta-pronunciation-\(UUID()).sqlite")
        defer { try? FileManager.default.removeItem(at: temporary) }
        var db: OpaquePointer?; precondition(sqlite3_open(temporary.path, &db) == SQLITE_OK)
        // Synthetic verification markers test policy, not a claim that these phonetic strings were curated.
        let sql = """
        CREATE TABLE records(id TEXT PRIMARY KEY,payload TEXT);
        CREATE TABLE entries(id TEXT,identity TEXT);
        CREATE TABLE aliases(id TEXT,canonical_id TEXT);
        INSERT INTO records VALUES('verified','{"id":"verified","word":"確認","language":"ja","reading":"かくにん","readingStatus":"verified","ipa":"test-only-IPA","ipaStatus":"verified"}');
        INSERT INTO entries VALUES('verified','ja:確認');
        INSERT INTO records VALUES('unverified','{"id":"unverified","word":"未確認","language":"ja","reading":"あやまったよみ","sourceStatus":"verified","ipa":"wrong"}');
        INSERT INTO entries VALUES('unverified','ja:未確認');
        """
        precondition(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK); sqlite3_close(db)
        let repository = PronunciationRepository(url: temporary)
        let verified = try await repository.evidence(word: "確認", dictionaryID: "verified", language: "ja-JP")
        precondition(verified?.verifiedReading == "かくにん" && verified?.verifiedIPA == "test-only-IPA")
        let unverified = try await repository.evidence(word: "未確認", dictionaryID: nil, language: "ja")
        precondition(unverified?.verifiedReading == nil && unverified?.verifiedIPA == nil, "Meaning verification must not verify reading/accent")
        let unknown = PronunciationPolicy.resolve(word: "未確認", userReading: "あやまったよみ", evidence: unverified, isUserCreated: true, hasDictionaryEntry: true)
        precondition(unknown.text == "未確認" && unknown.ipa == nil)
        var readingOnly = verified; readingOnly?.ipaStatus = nil
        let known = PronunciationPolicy.resolve(word: "確認", userReading: "", evidence: readingOnly, isUserCreated: false, hasDictionaryEntry: true)
        precondition(known.text == "かくにん")
        let user = PronunciationPolicy.resolve(word: "客", userReading: "きゃく", evidence: nil, isUserCreated: true, hasDictionaryEntry: false)
        precondition(user.text == "きゃく" && user.status != "確認済みの読み")
        let mismatch = try await repository.evidence(word: "編集された語", dictionaryID: "verified", language: "ja")
        precondition(mismatch == nil)
        let wrongLanguage = try await repository.evidence(word: "確認", dictionaryID: "verified", language: "en")
        precondition(wrongLanguage == nil)
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let realRepository = PronunciationRepository(url: root.appendingPathComponent("Snapta/Resources/snapta_dictionary.sqlite"))
        let imported = try await realRepository.evidence(word: "朝露", dictionaryID: nil, language: "ja")
        precondition(imported != nil && imported?.verifiedReading == nil && imported?.verifiedIPA == nil)
        let legacy = try await realRepository.evidence(word: "朝露", dictionaryID: "ja_00002", language: "ja")
        precondition(legacy != nil && legacy?.verifiedReading == nil)
        let voices = SpeechPolicy.availableVoices()
        precondition(voices.allSatisfy { $0.id.hasPrefix("com.apple.") })
        if let voice = SpeechPolicy.select(voices, language: "en-US", preferredID: nil) ?? voices.first {
            let plan = SpeechPlan(text: "test <&>\nnext", language: voice.language, voiceID: voice.id, rateScale: 0.875)
            precondition(plan.ssml.contains("87.5%") && plan.ssml.contains("&lt;&amp;&gt;") && plan.ssml.contains("120ms"))
            var ipaPlan = plan; ipaPlan.ipa = "tɛst"
            precondition(ipaPlan.utterance().attributedSpeechString.attribute(NSAttributedString.Key(AVSpeechSynthesisIPANotationAttribute), at: 0, effectiveRange: nil) as? String == "tɛst")
            let cache = SpeechAudioCache(root: FileManager.default.temporaryDirectory.appendingPathComponent("snapta-speech-cache-tests-\(UUID())"))
            var faster = plan; faster.rateScale = 0.9
            precondition(cache.key(plan) != cache.key(faster))
            var otherVoice = plan; otherVoice.voiceID += "-changed"
            precondition(cache.key(plan) != cache.key(otherVoice))
            var upgraded = plan; upgraded.voiceQuality = 3
            precondition(cache.key(plan) != cache.key(upgraded))
            var ssml = plan; ssml.useSSML = true
            precondition(cache.key(plan) != cache.key(ssml))
            print("Available Apple voices: \(voices.count); SSML parser: \(AVSpeechUtterance(ssmlRepresentation: plan.ssml) != nil)")
        }
        let service = JapaneseSpeechService(preferences: preferences, pronunciations: repository)
        let soundURL = FileManager.default.temporaryDirectory.appendingPathComponent("snapta-duck-\(UUID()).wav")
        defer { try? FileManager.default.removeItem(at: soundURL) }
        let format = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
        let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1600)!
        silence.frameLength = 1600
        memset(silence.floatChannelData![0], 0, 1600 * MemoryLayout<Float>.size)
        do { let file = try AVAudioFile(forWriting: soundURL, settings: format.settings); try file.write(from: silence) }
        let effect = try AVAudioPlayer(contentsOf: soundURL)
        let coordinator = SpeechAudioCoordinator.shared
        coordinator.register(effect, baseVolume: 0.38)
        coordinator.claim(service); try coordinator.begin(service)
        try await Task.sleep(for: .milliseconds(120))
        precondition(coordinator.isDucking && abs(effect.volume - 0.38 * 0.18) < 0.005)
        let replacement = JapaneseSpeechService(preferences: preferences, pronunciations: repository)
        coordinator.claim(replacement); try coordinator.begin(replacement)
        try await Task.sleep(for: .milliseconds(180))
        precondition(coordinator.isDucking, "An old owner must not release the new speech session")
        coordinator.end(replacement)
        try await Task.sleep(for: .milliseconds(280))
        precondition(!coordinator.isDucking && abs(effect.volume - 0.38) < 0.005)
        let task = Task { await service.speakText("This request is cancelled before playback.", language: "en") }
        task.cancel(); let completed = await task.value
        precondition(!completed && !service.isSpeaking)
        print("Speech: quality order, fallback, languages, preferences, strict reading/IPA evidence, SQLite/old IDs, SSML escaping, cache keys, cancellation passed")
    }
}

// Production service compiled unchanged; only UIKit-dependent entry type is a minimal fixture.
struct KarutaEntry {
    var word: String
    var reading: String
    var isUserCreated = false
    var dictionaryEntry: DictionaryWord?
    var meaningText = ""
}
