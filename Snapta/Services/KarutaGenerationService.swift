import Foundation
import NaturalLanguage
import Vision
import CoreML
import CryptoKit

struct GenerationRequest: Sendable {
    var theme: String
    var language = "ja"
    var difficulty: Int? = nil
    var count = 10
    // Explicit review workflow only; never silently recommend the unreviewed import.
    var includeUnreviewed = false
    var photograph: Data? = nil
    var context: [String] = []
    var excludedWords: Set<String> = []
    var excludedDictionaryIDs: Set<String> = []
    var categoryInterests: [String: Double] = [:]
}

struct GenerationCandidate: Identifiable, Sendable {
    var id: String { word.id }
    var word: DictionaryWord
    var relevance: Double
    var reason: String
    var categoryPrediction: String?
    var categoryScore: Double?
}

struct GenerationResult: Sendable {
    var candidates: [GenerationCandidate]
    var requested: Int
    var retrievalMethod: String
    var photoClues: [String]
    var notices: [String]
    var dictionaryCount: Int? = nil
}

/// Owns NaturalLanguage/Vision objects off the main actor. No request sends a photo over the network.
actor KarutaGenerationService {
    static let shared = KarutaGenerationService()
    private var words: [DictionaryWord] = []
    private var searchIndex: DictionarySearchIndex?
    private var vectorCache: [String: [Double]] = [:]
    private var embeddings: [String: NLEmbedding] = [:]
    private var dictionaryDigest = ""
    private var classifier: NLModel?
    private var multilingual: CoreMLTextEmbedding?
    private var loaded = false
    private let dictionaryURL: URL?
    private let categoryModelURL: URL?
    init(dictionaryURL: URL? = nil, categoryModelURL: URL? = nil) {
        self.dictionaryURL = dictionaryURL; self.categoryModelURL = categoryModelURL
    }
    private var cache: [String: GenerationResult] = [:]

    private func load() throws {
        guard !loaded else { return }
        if let url = dictionaryURL {
            if url.pathExtension == "sqlite" {
                let index = try DictionarySearchIndex(url: url); searchIndex = index; dictionaryDigest = index.digest
            } else {
                // Small fixtures and legacy seed remain injectable; never load the 30k source JSON at runtime.
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                let decoded = try JSONDecoder().decode([DictionaryWord].self, from: data)
                var seen = Set<String>(); var ids = Set<String>()
                words = decoded.filter {
                    !$0.word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !($0.definition ?? "").isEmpty &&
                    seen.insert(DictionaryIdentity.key(word: $0.word, language: $0.language)).inserted && ids.insert($0.id).inserted
                }
                dictionaryDigest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            }
        } else {
            guard let url = DictionarySearchIndex.packagedURL else { throw GenerationError.dictionaryMissing }
            let index = try DictionarySearchIndex(url: url); searchIndex = index; dictionaryDigest = index.digest
        }
        if let modelURL = categoryModelURL ?? Bundle.main.url(forResource: "SnaptaCategory", withExtension: "mlmodelc") {
            classifier = try? NLModel(contentsOf: modelURL)
        }
        multilingual = CoreMLTextEmbedding(dictionaryDigest: dictionaryDigest)
        loaded = true
    }

    private func embedding(for language: String) -> NLEmbedding? {
        if let existing = embeddings[language] { return existing }
        // A nil result means this OS/device does not provide that sentence model.
        guard let embedding = NLEmbedding.sentenceEmbedding(for: NLLanguage(rawValue: language)) else { return nil }
        embeddings[language] = embedding
        return embedding
    }

    private func vector(for word: DictionaryWord, language: String, embedding: NLEmbedding?) -> [Double]? {
        guard let embedding else { return nil }
        let key = dictionaryDigest + "|\(language)|\(embedding.revision)|" + word.id
        if let vector = vectorCache[key] { return vector }
        guard let vector = embedding.vector(for: word.searchText) else { return nil }
        if vectorCache.count >= 1024 { vectorCache.removeAll(keepingCapacity: true) }
        vectorCache[key] = vector
        return vector
    }

    func generate(_ request: GenerationRequest) async throws -> GenerationResult {
        try load(); try Task.checkCancellation()
        let clues = try request.photograph.map { try photoClues($0) } ?? []
        let query = String(([request.theme] + request.context + clues).joined(separator: " ").prefix(12000)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { throw GenerationError.noPhotoClues }
        let keyData = String(request.includeUnreviewed) + query + "|\(request.language)|\(request.difficulty ?? 0)|\(request.count)|" + request.excludedWords.sorted().joined(separator: ",") + request.excludedDictionaryIDs.sorted().joined(separator: ",") + request.categoryInterests.sorted(by: { $0.key < $1.key }).description
        let key = SHA256.hash(data: Data(keyData.utf8)).description
        if let cached = cache[key] { return cached }
        let embedding = embedding(for: request.language)
        let multilingualVector = try multilingual?.vector(for: query)
        let queryVector = multilingualVector ?? embedding?.vector(for: query)
        let predictions = classifier?.predictedLabelHypotheses(for: query, maximumCount: 1) ?? [:]
        let prediction = predictions.max { $0.value < $1.value }
        let queryTokens = Self.tokens(query, language: request.language)
        let queryWords = Self.tokens(query, language: request.language)
        let orderedTokens = queryWords.sorted { a, b in
            let aTheme = request.theme.contains(a), bTheme = request.theme.contains(b)
            return aTheme == bTheme ? a < b : aTheme
        }
        let pool: [DictionaryWord]
        if let searchIndex {
            pool = try searchIndex.candidates(tokens: orderedTokens, language: request.language, difficulty: request.difficulty,
                                              excludedIDs: request.excludedDictionaryIDs, excludedWords: request.excludedWords)
        } else { pool = words }
        var candidates: [GenerationCandidate] = []
        for word in pool {
            try Task.checkCancellation()
            guard (request.includeUnreviewed || (word.releaseApproved == true && word.meaningIsVerified)),
                  (word.language ?? "ja") == request.language,
                  request.difficulty == nil || Self.difficultyBand(word.difficulty) == request.difficulty,
                  !request.excludedDictionaryIDs.contains(word.id),
                  !request.excludedWords.contains(DictionaryIdentity.key(word: word.word, language: word.language)) else { continue }
            let tokens = Self.tokens(word.searchText + " " + word.visualText, language: request.language)
            let exact = Double(queryTokens.intersection(tokens).count)
            let contains = ([word.word, word.category ?? ""] + (word.tags ?? []) + (word.relatedWords ?? [])).contains { $0.count > 1 && query.localizedCaseInsensitiveContains($0) }
            let wordVector = multilingualVector == nil ? vector(for: word, language: request.language, embedding: embedding) : multilingual?.manifest.vectors[word.id]
            let semantic = Self.cosine(queryVector, wordVector) ?? 0
            // Retrieval cutoff is a ranking heuristic, not a probability or image accuracy threshold.
            guard exact > 0 || contains || semantic >= 0.48 else { continue }
            let categoryBoost = prediction?.key == word.category ? 0.12 * (prediction?.value ?? 0) : 0
            let interest = min(0.15, max(-0.15, (request.categoryInterests[word.category ?? ""] ?? 0) * 0.015))
            let score = min(2, exact * 0.18) + (contains ? 0.4 : 0) + max(0, semantic) + categoryBoost + interest
            candidates.append(GenerationCandidate(word: word, relevance: score, reason: exact > 0 || contains ? "テーマ・手がかりと一致" : "意味の近いことば", categoryPrediction: nil, categoryScore: nil))
        }
        candidates.sort { $0.relevance == $1.relevance ? $0.id < $1.id : $0.relevance > $1.relevance }
        var notices = ["収録語のみを使用しています。提供辞書の意味・出典は未検証です。"]
        if searchIndex != nil { notices.append("カテゴリーには仮分類・未分類があります。難易度未設定の語は難易度の絞り込みから除外します。") }
        if embedding == nil && multilingualVector == nil { notices.append("この端末ではこの言語の文章埋め込みを利用できないため、語句の一致で検索しました。") }
        if classifier == nil { notices.append("カテゴリー分類モデルは未導入です。辞書のカテゴリーを使用します。") }
        if request.photograph != nil { notices.append("写真はVisionの手がかりで検索しました。画像と単語の対応は確認が必要です。") }
        var final = Array(candidates.prefix(max(0, min(request.count, 30))))
        for index in final.indices {
            try Task.checkCancellation()
            let prediction = classifier?.predictedLabelHypotheses(for: final[index].word.searchText + " " + String(query.prefix(1000)), maximumCount: 1).max { $0.value < $1.value }
            final[index].categoryPrediction = prediction?.key; final[index].categoryScore = prediction?.value
        }
        let result = GenerationResult(candidates: final, requested: request.count,
                                      retrievalMethod: multilingualVector != nil ? "全文索引＋多言語Core ML再順位付け" : embedding == nil ? "語句検索（全文索引）" : "全文索引＋Natural Language再順位付け", photoClues: clues, notices: notices, dictionaryCount: searchIndex?.wordCount ?? words.count)
        if cache.count >= 32 { cache.removeAll() }
        cache[key] = result
        return result
    }

    func assessPhoto(_ data: Data, for word: DictionaryWord) throws -> PhotoAssessment {
        try Task.checkCancellation()
        if let match = try MultimodalMatcher.shared.assess(image: data, wordID: word.id) { return match }
        let clues = try photoClues(data)
        let expected = Self.tokens(word.visualText, language: word.language ?? "ja")
        let observed = Set(clues.flatMap { Self.tokens($0, language: "en") })
        let matched = !expected.isDisjoint(with: observed)
        return PhotoAssessment(method: "Vision手がかり照合", modelID: nil, similarity: nil,
                               tier: matched ? .candidate : .discovery,
                               message: matched ? "関連する手がかりが見つかりました。意味に合う写真か確認してください。" : "関連性を確かめられませんでした。別の写真も試せます。この写真を選ぶこともできます。")
    }

    private func photoClues(_ data: Data) throws -> [String] {
        let classify = VNClassifyImageRequest()
        let text = VNRecognizeTextRequest(); text.recognitionLanguages = ["ja-JP", "en-US"]; text.recognitionLevel = .accurate
        let handler = VNImageRequestHandler(data: data)
        try handler.perform([classify, text])
        let labels = (classify.results ?? []).filter { $0.confidence >= 0.1 }.prefix(12).map(\.identifier)
        let strings = (text.results ?? []).prefix(12).compactMap { $0.topCandidates(1).first?.string }
        return Array(labels) + strings
    }
    static func difficultyBand(_ value: Int?) -> Int? { value.map { $0 <= 1 ? 1 : $0 == 2 ? 2 : 3 } }
    static func tokens(_ text: String, language: String) -> Set<String> {
        let tokenizer = NLTokenizer(unit: .word); tokenizer.string = text; tokenizer.setLanguage(NLLanguage(rawValue: language))
        var result = Set<String>()
        let ignored: Set<String> = ["の", "に", "を", "は", "が", "と", "や", "で", "から", "する", "した", "こと", "もの", "ある", "いる", "なる", "ため", "よう", "など", "the", "a", "of", "and", "in", "to"]
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let token = DictionaryIdentity.normalized(String(text[range]))
            if !token.isEmpty && !ignored.contains(token) { result.insert(token) }; return true
        }
        return result
    }
    static func cosine(_ a: [Double]?, _ b: [Double]?) -> Double? {
        guard let a, let b, !a.isEmpty, a.count == b.count, a.allSatisfy(\.isFinite), b.allSatisfy(\.isFinite) else { return nil }
        let normA = sqrt(a.reduce(0) { $0 + $1 * $1 }); let normB = sqrt(b.reduce(0) { $0 + $1 * $1 })
        guard normA > 0 && normB > 0 else { return nil }
        return max(-1, min(1, zip(a, b).reduce(0) { $0 + $1.0 * $1.1 } / (normA * normB)))
    }
}

enum GenerationError: LocalizedError {
    case dictionaryMissing, noPhotoClues
    var errorDescription: String? {
        switch self {
        case .dictionaryMissing: "辞書データを読み込めませんでした。"
        case .noPhotoClues: "写真から手がかりが見つかりませんでした。別の写真やテーマを試してみよう。"
        }
    }
}
