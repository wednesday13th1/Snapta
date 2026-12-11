import Foundation
import CoreML

// Image matching is deliberately unavailable in this macOS test; do not fabricate cross-modal vectors.
final class MultimodalMatcher {
    static let shared = MultimodalMatcher()
    func assess(image: Data, wordID: String) throws -> PhotoAssessment? { nil }
}

@main struct GenerationServiceTests {
    static func main() async throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let dictionary = root.appendingPathComponent("Snapta/Resources/snapta_coreml_seed.json")
        let words = try JSONDecoder().decode([DictionaryWord].self, from: Data(contentsOf: dictionary))
        precondition(words.count == 20 && Set(words.map(\.id)).count == 20)
        precondition(words.allSatisfy { !$0.meaningIsVerified && ($0.imageCandidates ?? []).isEmpty })
        let roundtrip = try JSONDecoder().decode([DictionaryWord].self, from: JSONEncoder().encode(words))
        precondition(roundtrip == words)
        let minimal = try JSONDecoder().decode(DictionaryWord.self, from: Data(#"{"id":"minimal","word":"葉"}"#.utf8))
        precondition(minimal.definition == nil && !minimal.meaningIsVerified)
        let metadata = try JSONDecoder().decode(DictionaryWord.self, from: Data(#"{"id":"meta","word":"葉","source":{"url":"https://example.test","verified":false},"license":["unknown",null]}"#.utf8))
        let metadataRoundtrip = try JSONDecoder().decode(DictionaryWord.self, from: JSONEncoder().encode(metadata))
        precondition(metadataRoundtrip == metadata)
        let modelURL = try await MLModel.compileModel(at: root.appendingPathComponent("Snapta/Resources/SnaptaCategory.mlmodel"))
        let service = KarutaGenerationService(dictionaryURL: dictionary, categoryModelURL: modelURL)
        let safe = try await service.generate(GenerationRequest(theme: "植物"))
        precondition(safe.candidates.isEmpty, "Unreviewed entries must not be recommended by default")
        let request = GenerationRequest(theme: "植物", count: 30, includeUnreviewed: true)
        let result = try await service.generate(request)
        precondition(!result.candidates.isEmpty && result.candidates.count < 30)
        precondition(result.candidates.allSatisfy { candidate in words.contains { $0.id == candidate.id } })
        precondition(result.candidates.first?.categoryPrediction != nil)
        let second = try await service.generate(request)
        precondition(second.candidates.map(\.id) == result.candidates.map(\.id), "Deterministic cache")
        let excluded = Set(words.map { DictionaryIdentity.key(word: $0.word, language: $0.language) })
        let none = try await service.generate(GenerationRequest(theme: "植物", includeUnreviewed: true, excludedWords: excluded))
        precondition(none.candidates.isEmpty)
        let idsExcluded = try await service.generate(GenerationRequest(theme: "植物", includeUnreviewed: true, excludedDictionaryIDs: Set(words.map(\.id))))
        precondition(idsExcluded.candidates.isEmpty)
        let unsupported = try await service.generate(GenerationRequest(theme: "botany", language: "en"))
        precondition(unsupported.candidates.isEmpty, "Do not invent translations")
        let advanced = try await service.generate(GenerationRequest(theme: "植物", difficulty: 3, includeUnreviewed: true))
        precondition(advanced.candidates.allSatisfy { ($0.word.difficulty ?? 0) >= 3 })
        precondition(KarutaGenerationService.cosine([1,0],[0,1]) == 0)
        precondition(KarutaGenerationService.cosine([1,0],[1,0]) == 1)
        precondition(KarutaGenerationService.cosine([0,0],[1,0]) == nil)
        precondition(KarutaGenerationService.cosine([1],[1,0]) == nil)
        precondition(KarutaGenerationService.cosine([.nan],[1]) == nil)
        let task = Task { try await service.generate(request) }; task.cancel()
        do { _ = try await task.value; preconditionFailure("Cancellation must throw") } catch is CancellationError {} catch { throw error }
        let tokenizer = CoreMLTextEmbedding.Tokenizer(vocab: ["[PAD]":0,"[UNK]":1,"[CLS]":2,"[SEP]":3,"葉":4,"hello":5,"##s":6,"!":7],lowercase:true,stripAccents:true,chineseCharacters:true,maxLength:8,fixtures:[])
        precondition(CoreMLTextEmbedding.tokenize("葉 Hellos!", using: tokenizer) == [2,4,5,6,7,3,0,0])
        let large = KarutaGenerationService(dictionaryURL: root.appendingPathComponent("Snapta/Resources/snapta_dictionary.sqlite"), categoryModelURL: modelURL)
        let largeStart = ContinuousClock.now
        let largeResult = try await large.generate(GenerationRequest(theme: "宇宙", count: 10, includeUnreviewed: true))
        print("30k generation (cold service): \(largeStart.duration(to: .now))")
        precondition(largeResult.dictionaryCount == 30012 && !largeResult.candidates.isEmpty)
        precondition(largeResult.candidates.allSatisfy { !$0.word.meaningIsVerified })
        precondition(KarutaGenerationService.difficultyBand(nil) == nil)
        print("Generation: schema/provenance, real model inference, dictionary-only ranking, cache, exclusion, difficulty, language, cosine, cancellation, tokenizer passed")
    }
}
