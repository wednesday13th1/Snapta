import Foundation
import CoreML
import CryptoKit

/// Optional multilingual SentenceTransformer export. Never mix this vector space with NLEmbedding or SigLIP.
/// WordPiece contract is validated against exporter-produced tokenization fixtures before use.
final class CoreMLTextEmbedding {
    struct Fixture: Codable { var text: String; var ids: [Int] }
    struct Tokenizer: Codable {
        var vocab: [String: Int]
        var lowercase: Bool
        var stripAccents: Bool
        var chineseCharacters: Bool
        var maxLength: Int
        var fixtures: [Fixture]
    }
    struct Manifest: Codable {
        var schemaVersion: Int
        var modelID: String
        var modelName: String
        var dictionarySHA256: String
        var dimension: Int
        var tokenizer: Tokenizer
        var vectors: [String: [Double]]
    }
    let manifest: Manifest
    private let model: MLModel
    init?(dictionaryDigest: String) {
        guard let url = Bundle.main.url(forResource: "text-embedding", withExtension: "json"),
              let data = try? Data(contentsOf: url), let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
              manifest.schemaVersion == 1, manifest.dictionarySHA256 == dictionaryDigest,
              manifest.dimension > 0, manifest.tokenizer.maxLength >= 3,
              manifest.vectors.values.allSatisfy({ $0.count == manifest.dimension && $0.allSatisfy(\.isFinite) }),
              !manifest.tokenizer.fixtures.isEmpty,
              manifest.tokenizer.fixtures.allSatisfy({ Self.tokenize($0.text, using: manifest.tokenizer) == $0.ids }),
              let modelURL = Bundle.main.url(forResource: manifest.modelName, withExtension: "mlmodelc"),
              let model = try? MLModel(contentsOf: modelURL),
              (model.modelDescription.metadata[.creatorDefinedKey] as? [String: String])?["snapta.modelID"] == manifest.modelID else { return nil }
        self.manifest = manifest; self.model = model
    }
    func vector(for text: String) throws -> [Double]? {
        let ids = Self.tokenize(text, using: manifest.tokenizer)
        let input = try MLMultiArray(shape: [1, NSNumber(value: ids.count)], dataType: .int32)
        let mask = try MLMultiArray(shape: [1, NSNumber(value: ids.count)], dataType: .int32)
        let pad = manifest.tokenizer.vocab["[PAD]"] ?? 0
        for (index,id) in ids.enumerated() { input[index] = NSNumber(value: id); mask[index] = NSNumber(value: id == pad ? 0 : 1) }
        let result = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["input_ids": input, "attention_mask": mask]))
        guard let value = result.featureValue(for: "embedding")?.multiArrayValue, value.count == manifest.dimension else { return nil }
        let vector = (0..<value.count).map { value[$0].doubleValue }
        return vector.allSatisfy(\.isFinite) ? vector : nil
    }
    static func tokenize(_ text: String, using spec: Tokenizer) -> [Int] {
        let unknown = spec.vocab["[UNK]"] ?? 100
        var clean = ""
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if value == 0 || value == 0xfffd { continue }
            if CharacterSet.whitespacesAndNewlines.contains(scalar) { clean.append(" "); continue }
            if CharacterSet.controlCharacters.contains(scalar) { continue }
            let chinese = (0x4e00...0x9fff).contains(value) || (0x3400...0x4dbf).contains(value) || (0x20000...0x2a6df).contains(value) || (0x2a700...0x2b73f).contains(value) || (0x2b740...0x2b81f).contains(value) || (0x2b820...0x2ceaf).contains(value) || (0xf900...0xfaff).contains(value) || (0x2f800...0x2fa1f).contains(value)
            let punctuation = CharacterSet.punctuationCharacters.contains(scalar) || (33...47).contains(value) || (58...64).contains(value) || (91...96).contains(value) || (123...126).contains(value)
            if (spec.chineseCharacters && chinese) || punctuation { clean += " " + String(scalar) + " " } else { clean += String(scalar) }
        }
        if spec.lowercase { clean = clean.lowercased() }
        if spec.stripAccents { clean = clean.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX")) }
        var ids = [spec.vocab["[CLS]"] ?? 101]
        for token in clean.split(whereSeparator: \.isWhitespace) {
            let chars = Array(token)
            if chars.count > 100 { ids.append(unknown); continue }
            var parts: [Int] = []; var start = 0; var failed = false
            while start < chars.count {
                var end = chars.count; var found: Int?
                while start < end {
                    let piece = (start == 0 ? "" : "##") + String(chars[start..<end])
                    if let id = spec.vocab[piece] { found = id; break }; end -= 1
                }
                guard let found else { failed = true; break }
                parts.append(found); start = end
            }
            ids += failed ? [unknown] : parts
        }
        ids = Array(ids.prefix(spec.maxLength - 2 + 1)); ids.append(spec.vocab["[SEP]"] ?? 102)
        ids += Array(repeating: spec.vocab["[PAD]"] ?? 0, count: max(0, spec.maxLength - ids.count))
        return ids
    }
}
