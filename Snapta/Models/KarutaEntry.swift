import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct KarutaEntry: Identifiable, Codable, Equatable {
    var id = UUID()
    var word: String
    var reading: String
    var imageTitle: String
    var symbol: String
    var imageData: Data?
    var isUserCreated = false
    var meaning: String?
    var category: String?
    var note: String?
    var learnedAt: Date?
    var example: String?
    var explanation: String?
    var dictionaryEntry: DictionaryWord?
    var creationMethod: CardCreationMethod?
    var imageAssessment: CardImageAssessment?
    var contentReviewedAt: Date?
    var discoveredAt: Date?
    var generationTheme: String?
    var generationRetrievalMethod: String?
    var remixSourceCardID: UUID?
    var remixCreator: String?
    var remixPermissionGranted: Bool?
    // Explicit remote publication consent; never set when saving or attaching a photo.
    var publicationConsentAt: Date?

    var originTitle: String { (creationMethod?.title ?? (isUserCreated ? "ユーザー作成" : "公式")) + (discoveredAt == nil ? "" : "・自分で発見") }
    var needsDiscovery: Bool { imageData == nil }
    var discoveryHintText: String {
        dictionaryEntry?.discoveryHint ?? "ことばの意味を手がかりに、身の回りを探してみよう。"
    }
    var collectionIdentity: String { DictionaryIdentity.key(word: word, language: dictionaryEntry?.language) }

    var sharingText: String {
        var text = "\(word)（\(reading)）: \(meaningText)"
        if let dictionaryEntry {
            if !dictionaryEntry.meaningIsVerified { text += "\n意味・出典は未検証" }
            if meaningText != dictionaryEntry.definition { text += "\n原文から編集あり" }
            if !dictionaryEntry.attributionText.isEmpty { text += "\n" + dictionaryEntry.attributionText }
        }
        return text
    }
    var image: UIImage? { imageData.flatMap(UIImage.init(data:)) }
    var meaningText: String {
        meaning.flatMap { $0.isEmpty ? nil : $0 }
            ?? note.flatMap { $0.isEmpty ? nil : $0 }
            ?? imageTitle
    }
    private var starter: KarutaEntry? {
        guard !isUserCreated else { return nil }
        return LearningFlow.starterEntries.first { $0.word == word }
    }
    var explanationText: String? { nonempty(explanation) ?? nonempty(starter?.explanation) }
    var exampleText: String? { nonempty(example) ?? nonempty(starter?.example) }
    private func nonempty(_ text: String?) -> String? {
        guard let value = text?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
    var categoryText: String { category.flatMap { $0.isEmpty ? nil : $0 } ?? "理科" }
    var isLearned: Bool { imageData != nil }
}
