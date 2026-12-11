import Foundation
import NaturalLanguage
import CryptoKit

// Build with DictionaryWord.swift and run with SEED_JSON OUTPUT_JSON LANGUAGE.
@main struct PrecomputeEmbeddings {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 4 else { fatalError("Usage: precompute SEED OUTPUT LANGUAGE") }
        guard let embedding = NLEmbedding.sentenceEmbedding(for: NLLanguage(rawValue: args[3])) else {
            fputs("Sentence embeddings for this language are unavailable on this host. Use export_text_model.py or device-side cache.\n", stderr)
            exit(2)
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: args[1]))
        let words = try JSONDecoder().decode([DictionaryWord].self, from: data)
        let vectors = Dictionary(uniqueKeysWithValues: words.filter { ($0.language ?? "ja") == args[3] }.compactMap { word in embedding.vector(for: word.searchText).map { (word.id,$0) } })
        let result: [String: Any] = ["schemaVersion":1,"dictionarySHA256":SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined(),"modelID":"apple-sentence-\(args[3])-r\(embedding.revision)","language":args[3],"dimension":embedding.dimension,"vectors":vectors]
        try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]).write(to: URL(fileURLWithPath: args[2]), options: .atomic)
    }
}
