import Foundation
import SQLite3

/// Bundled dictionary is immutable; user collections are never opened here.
/// Access is serialized by KarutaGenerationService. Only ranked, unexcluded rows are decoded.
final class DictionarySearchIndex {
    private var db: OpaquePointer?
    let digest: String
    let wordCount: Int
    private(set) var lastDecodedCount = 0
    private(set) var lastScannedCount = 0
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(url: URL) throws {
        var connection: OpaquePointer?
        guard sqlite3_open_v2(url.path, &connection, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            if let connection { sqlite3_close(connection) }; throw DictionaryIndexError.unavailable
        }
        db = connection
        do {
            try Self.execute(connection, "PRAGMA query_only=ON; PRAGMA cache_size=-2048; PRAGMA mmap_size=8388608; PRAGMA temp_store=MEMORY;")
            let metadata = try Self.metadata(connection)
            guard metadata["schemaVersion"] == "1", let count = Int(metadata["wordCount"] ?? ""), count > 0,
                  let digest = metadata["dictionarySHA256"], digest.count == 64 else { throw DictionaryIndexError.unavailable }
            wordCount = count; self.digest = digest
        } catch { sqlite3_close(connection); db = nil; throw error }
    }
    deinit { sqlite3_close(db) }

    static var packagedURL: URL? { Bundle.main.url(forResource: "snapta_dictionary", withExtension: "sqlite") }
    static var packagedDigest: String? {
        guard let url = Bundle.main.url(forResource: "snapta_dictionary", withExtension: "json"),
              let data = try? Data(contentsOf: url), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["dictionarySHA256"] as? String
    }

    func candidates(tokens: [String], language: String, difficulty: Int?, excludedIDs: Set<String>, excludedWords: Set<String>, limit: Int = 384) throws -> [DictionaryWord] {
        try Task.checkCancellation()
        lastDecodedCount = 0; lastScannedCount = 0
        var terms: [String] = []; var seenTerms = Set<String>()
        // Keep explicit theme tokens ahead of collection context even when the query reaches its bound.
        tokenLoop: for token in tokens.prefix(128) {
            for term in Self.terms(token, query: true) where seenTerms.insert(term).inserted {
                terms.append(term)
                if terms.count >= 128 { break tokenLoop }
            }
        }
        guard !terms.isEmpty else { return [] }
        let excluded = try canonicalIDs(excludedIDs)
        var statement: OpaquePointer?
        let sql = """
        SELECT entries.id, entries.identity FROM search
        JOIN entries ON entries.rowid = search.rowid
        WHERE search MATCH ? AND entries.language = ? \(difficulty == nil ? "" : "AND entries.difficulty = ?")
        ORDER BY rank LIMIT 4096
        """
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw DictionaryIndexError.unavailable }
        defer { sqlite3_finalize(statement); sqlite3_progress_handler(db, 0, nil, nil) }
        sqlite3_progress_handler(db, 1000, { _ in Task.isCancelled ? 1 : 0 }, nil)
        let match = terms.map { "\"\($0)\"" }.joined(separator: " OR ")
        sqlite3_bind_text(statement, 1, match, -1, transient)
        sqlite3_bind_text(statement, 2, language, -1, transient)
        if let difficulty { sqlite3_bind_int(statement, 3, Int32(difficulty)) }
        var payloadStatement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT payload FROM records WHERE id = ?", -1, &payloadStatement, nil) == SQLITE_OK else { throw DictionaryIndexError.unavailable }
        defer { sqlite3_finalize(payloadStatement) }
        var result: [DictionaryWord] = []; let decoder = JSONDecoder()
        while true {
            try Task.checkCancellation()
            let status = sqlite3_step(statement)
            if status == SQLITE_DONE { break }
            if status == SQLITE_INTERRUPT { throw CancellationError() }
            guard status == SQLITE_ROW else { throw DictionaryIndexError.unavailable }
            lastScannedCount += 1
            let id = Self.string(statement, 0); let identity = Self.string(statement, 1)
            guard !excluded.contains(id), !excludedWords.contains(identity) else { continue }
            sqlite3_reset(payloadStatement); sqlite3_clear_bindings(payloadStatement)
            sqlite3_bind_text(payloadStatement, 1, id, -1, transient)
            guard sqlite3_step(payloadStatement) == SQLITE_ROW else { throw DictionaryIndexError.unavailable }
            let payload = Self.string(payloadStatement, 0)
            let word = try decoder.decode(DictionaryWord.self, from: Data(payload.utf8))
            lastDecodedCount += 1; result.append(word)
            if result.count >= max(1, min(limit, 512)) { break }
        }
        return result
    }

    private func canonicalIDs(_ ids: Set<String>) throws -> Set<String> {
        guard !ids.isEmpty else { return [] }
        var result = ids; var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT canonical_id FROM aliases WHERE id = ?", -1, &statement, nil) == SQLITE_OK else { throw DictionaryIndexError.unavailable }
        defer { sqlite3_finalize(statement) }
        for id in ids {
            try Task.checkCancellation(); sqlite3_reset(statement); sqlite3_clear_bindings(statement)
            sqlite3_bind_text(statement, 1, id, -1, transient)
            let status = sqlite3_step(statement)
            if status == SQLITE_ROW { result.insert(Self.string(statement, 0)) }
            else if status != SQLITE_DONE { throw DictionaryIndexError.unavailable }
        }
        return result
    }

    /// Same deterministic Unicode n-gram contract as build_dictionary_index.py (no OS tokenizer dependency).
    static func terms(_ text: String, query: Bool) -> [String] {
        let normalized = text.precomposedStringWithCompatibilityMapping.lowercased()
        var runs: [[Unicode.Scalar]] = []; var current: [Unicode.Scalar] = []
        for scalar in normalized.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) { current.append(scalar) }
            else if !current.isEmpty { runs.append(current); current = [] }
        }
        if !current.isEmpty { runs.append(current) }
        var terms = Set<String>()
        for run in runs {
            if run.allSatisfy({ $0.isASCII }) {
                let token = String(String.UnicodeScalarView(run)).utf8.map { String(format: "%02x", $0) }.joined()
                terms.insert("w" + token)
            }
            if !query || run.count == 1 { for scalar in run { terms.insert("u" + String(scalar.value, radix: 16)) } }
            if run.count > 1 {
                for pair in zip(run, run.dropFirst()) { terms.insert("b" + String(pair.0.value, radix: 16) + "z" + String(pair.1.value, radix: 16)) }
            }
        }
        return terms.sorted()
    }
    private static func metadata(_ db: OpaquePointer?) throws -> [String: String] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT key,value FROM metadata", -1, &statement, nil) == SQLITE_OK else { throw DictionaryIndexError.unavailable }
        defer { sqlite3_finalize(statement) }; var values: [String: String] = [:]
        while sqlite3_step(statement) == SQLITE_ROW { values[string(statement, 0)] = string(statement, 1) }
        return values
    }
    private static func string(_ statement: OpaquePointer?, _ index: Int32) -> String {
        sqlite3_column_text(statement, index).map { String(cString: $0) } ?? ""
    }
    private static func execute(_ db: OpaquePointer?, _ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw DictionaryIndexError.unavailable }
    }
}

enum DictionaryIndexError: LocalizedError {
    case unavailable
    var errorDescription: String? { "辞書の検索データを開けませんでした。保存済みカードは変更されていません。" }
}
