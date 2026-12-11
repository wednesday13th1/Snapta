import Foundation
import Combine

@MainActor final class SpeechPreferences: ObservableObject {
    static let shared = SpeechPreferences()
    private let defaults: UserDefaults
    @Published var rateScale: Double { didSet { defaults.set(SpeechPolicy.validScale(rateScale), forKey: "snapta.speech.rateScale.v1") } }
    @Published var japaneseVoiceID: String { didSet { defaults.set(japaneseVoiceID, forKey: "snapta.speech.voice.ja.v1") } }
    @Published var englishVoiceID: String { didSet { defaults.set(englishVoiceID, forKey: "snapta.speech.voice.en.v1") } }
    @Published var useSSML: Bool { didSet { defaults.set(useSSML, forKey: "snapta.speech.ssml.v1") } }
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        rateScale = defaults.object(forKey: "snapta.speech.rateScale.v1").map { _ in SpeechPolicy.validScale(defaults.double(forKey: "snapta.speech.rateScale.v1")) } ?? SpeechPolicy.initialRateScale
        japaneseVoiceID = defaults.string(forKey: "snapta.speech.voice.ja.v1") ?? ""
        englishVoiceID = defaults.string(forKey: "snapta.speech.voice.en.v1") ?? ""
        useSSML = defaults.bool(forKey: "snapta.speech.ssml.v1")
    }
    func preferredID(for language: String) -> String? { let value = SpeechPolicy.baseLanguage(language) == "en" ? englishVoiceID : japaneseVoiceID; return value.isEmpty ? nil : value }
    func setVoice(_ id: String, language: String) { if SpeechPolicy.baseLanguage(language) == "en" { englishVoiceID = id } else { japaneseVoiceID = id } }
}
