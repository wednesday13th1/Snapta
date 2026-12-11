import Foundation
import AVFoundation
import NaturalLanguage

struct SpeechVoiceOption: Identifiable, Equatable {
    var id: String
    var name: String
    var language: String
    var quality: Int
    var qualityTitle: String { quality >= 3 ? "最高品質" : quality == 2 ? "高品質" : "標準" }
}

enum SpeechPolicy {
    static let initialRateScale = 0.875
    static func validScale(_ value: Double) -> Double { value.isFinite && (0.75...1.15).contains(value) ? value : initialRateScale }
    static func baseLanguage(_ value: String) -> String {
        if ["日本語", "japanese"].contains(value.lowercased()) { return "ja" }
        if ["英語", "english"].contains(value.lowercased()) { return "en" }
        return value.replacingOccurrences(of: "_", with: "-").split(separator: "-").first.map(String.init)?.lowercased() ?? "ja"
    }
    static func locale(for language: String) -> String { baseLanguage(language) == "en" ? (language.contains("-") ? language : "en-US") : "ja-JP" }
    static func language(for text: String, fallback: String?) -> String {
        let recognizer = NLLanguageRecognizer(); recognizer.processString(text)
        if let language = recognizer.dominantLanguage, [.japanese, .english].contains(language) { return locale(for: language.rawValue) }
        return locale(for: fallback ?? "ja")
    }
    static func availableVoices() -> [SpeechVoiceOption] {
        AVSpeechSynthesisVoice.speechVoices().filter {
            // Exclude third-party providers, novelty and Personal Voice without requesting personal data access.
            $0.identifier.hasPrefix("com.apple.") && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice)
        }.map { .init(id: $0.identifier, name: $0.name, language: $0.language, quality: Int($0.quality.rawValue)) }
    }
    static func sortedVoices(_ voices: [SpeechVoiceOption], language: String) -> [SpeechVoiceOption] {
        let systemDefaultID = AVSpeechSynthesisVoice(language: language)?.identifier
        return voices.filter { baseLanguage($0.language) == baseLanguage(language) }.sorted {
            if $0.quality != $1.quality { return $0.quality > $1.quality }
            if ($0.language == language) != ($1.language == language) { return $0.language == language }
            if ($0.id == systemDefaultID) != ($1.id == systemDefaultID) { return $0.id == systemDefaultID }
            if $0.name != $1.name { return $0.name < $1.name }
            return $0.id < $1.id
        }
    }
    static func select(_ voices: [SpeechVoiceOption], language: String, preferredID: String?) -> SpeechVoiceOption? {
        let candidates = sortedVoices(voices, language: language)
        if let preferredID, let preferred = candidates.first(where: { $0.id == preferredID }) { return preferred }
        return candidates.first
    }
    static func xmlEscape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&apos;")
    }
}

struct SpeechPlan: Equatable, Sendable {
    var text: String
    var language: String
    var voiceID: String
    var rateScale: Double
    var ipa: String? = nil
    var useSSML = false
    var isBaseline = false
    var voiceQuality = 0
    func utterance() -> AVSpeechUtterance {
        let utterance: AVSpeechUtterance
        if let ipa, !ipa.isEmpty {
            let attributed = NSAttributedString(string: text, attributes: [NSAttributedString.Key(AVSpeechSynthesisIPANotationAttribute): ipa])
            utterance = AVSpeechUtterance(attributedString: attributed)
        } else if useSSML, let ssml = AVSpeechUtterance(ssmlRepresentation: self.ssml) { utterance = ssml }
        else { utterance = AVSpeechUtterance(string: text) }
        if !isBaseline { utterance.prefersAssistiveTechnologySettings = false }
        utterance.voice = AVSpeechSynthesisVoice(identifier: voiceID)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * Float(rateScale)
        utterance.pitchMultiplier = 1; utterance.volume = 1
        utterance.preUtteranceDelay = isBaseline ? 0 : 0.06
        utterance.postUtteranceDelay = isBaseline ? 0 : 0.12
        return utterance
    }
    var ssml: String {
        // Prosody rate belongs in SSML; setting utterance.rate alone has no effect on SSML utterances.
        let rate = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), rateScale * 100)
        let body = SpeechPolicy.xmlEscape(text).replacingOccurrences(of: "\n", with: "<break time=\"120ms\"/>")
        return "<speak version=\"1.0\"><prosody rate=\"\(rate)%\">\(body)</prosody></speak>"
    }
}
