import Foundation
import Darwin

@main struct DictionaryIndexTests {
    static func main() throws {
        let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Snapta/Resources/snapta_dictionary.sqlite")
        let clock = ContinuousClock(); let start = clock.now
        let index = try DictionarySearchIndex(url: url)
        let opening = start.duration(to: clock.now)
        precondition(index.wordCount == 30012)
        let themes = ["宇宙", "植物", "建築", "野球", "サイバー", "伝統文化", "食文化", "動物", "科学", "写真", "音楽", "自然", "気象", "地学", "葉", "水", "木", "太陽", "city", "森林"]
        var milliseconds: [Double] = []
        for theme in themes {
            let start = clock.now
            let hits = try index.candidates(tokens: [theme], language: "ja", difficulty: nil, excludedIDs: [], excludedWords: [])
            let elapsed = start.duration(to: clock.now)
            milliseconds.append(Double(elapsed.components.seconds)*1000 + Double(elapsed.components.attoseconds)/1e15)
            precondition(hits.count <= 384 && index.lastDecodedCount <= 384 && index.lastScannedCount <= 4096)
            precondition(hits.allSatisfy { !$0.meaningIsVerified })
        }
        let imported = try index.candidates(tokens: ["朝露"], language: "ja", difficulty: nil, excludedIDs: [], excludedWords: [])
        precondition(imported.contains { $0.word == "朝露" && $0.sourceStatus == "dictionary_imported_needs_review" && $0.releaseApproved == false && $0.licenseURL != nil })
        let excluded = try index.candidates(tokens: ["朝露"], language: "ja", difficulty: nil, excludedIDs: ["ja_00002"], excludedWords: [])
        precondition(!excluded.contains { $0.word == "朝露" }, "Old saved IDs must suppress their newly imported alias")
        let byWord = try index.candidates(tokens: ["朝露"], language: "ja", difficulty: nil, excludedIDs: [], excludedWords: [DictionaryIdentity.key(word: "朝露", language: "ja")])
        precondition(!byWord.contains { $0.word == "朝露" })
        let advanced = try index.candidates(tokens: ["植物"], language: "ja", difficulty: 3, excludedIDs: [], excludedWords: [])
        precondition(advanced.allSatisfy { $0.difficulty != nil && $0.difficulty! >= 3 }, "Unknown difficulty is not beginner/advanced")
        let english = try index.candidates(tokens: ["植物"], language: "en", difficulty: nil, excludedIDs: [], excludedWords: [])
        precondition(english.isEmpty)
        let punctuation = try index.candidates(tokens: ["\" OR *); DROP TABLE entries; --"], language: "ja", difficulty: nil, excludedIDs: [], excludedWords: [])
        precondition(punctuation.count <= 384)
        let preserved = try DictionarySearchIndex(url: url); precondition(preserved.wordCount == index.wordCount)
        milliseconds.sort()
        let report = "Index open: \(opening); 20 uncached queries p50 \(milliseconds[milliseconds.count/2]) ms; p95 \(milliseconds[Int(Double(milliseconds.count-1)*0.95)]) ms; max \(milliseconds.last!) ms"
        var usage = rusage(); getrusage(RUSAGE_SELF, &usage)
        print("Peak RSS: \(Double(usage.ru_maxrss) / 1048576) MiB")
        print(report)
        print("Dictionary index: bounded decode, preserved provenance, legacy aliases, unknown difficulty, language, safe query binding passed")
    }
}
