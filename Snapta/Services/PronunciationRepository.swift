import Foundation
import SQLite3

struct PronunciationEvidence: Codable, Equatable, Sendable {
    var id: String
    var word: String
    var language: String?
    var reading: String?
    var readingStatus: String?
    var definition: String?
    var ipa: String?
    var ipaStatus: String?
    var verifiedReading: String? { readingStatus == "verified" ? nonempty(reading) : nil }
    var verifiedIPA: String? { ipaStatus == "verified" ? nonempty(ipa) : nil }
    private func nonempty(_ text: String?) -> String? { text.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } }
}

/// Exact, indexed lookups into the existing immutable dictionary. Source/meaning verification is NOT reading verification.
actor PronunciationRepository {
    static let shared = PronunciationRepository()
    private var db: OpaquePointer?
    private let url: URL?
    private var attempted = false
    private var cache: [String: PronunciationEvidence] = [:]
    private var misses = Set<String>()
    init(url: URL? = nil) { self.url = url }
    deinit { sqlite3_close(db) }
    func evidence(word: String, dictionaryID: String?, language: String) throws -> PronunciationEvidence? {
        try Task.checkCancellation()
        let key = (dictionaryID ?? "") + "|" + DictionaryIdentity.key(word: word, language: SpeechPolicy.baseLanguage(language))
        if let cached = cache[key] { return cached }; if misses.contains(key) { return nil }
        if !attempted {
            attempted = true
            if let path = url ?? Bundle.main.url(forResource: "snapta_dictionary", withExtension: "sqlite") {
                var connection: OpaquePointer?
                if sqlite3_open_v2(path.path, &connection, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK {
                    db = connection; sqlite3_exec(db, "PRAGMA query_only=ON; PRAGMA cache_size=-512", nil, nil, nil)
                } else { sqlite3_close(connection) }
            }
        }
        guard let db else { return nil }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let sql = dictionaryID == nil ? "SELECT records.payload FROM entries JOIN records ON records.id=entries.id WHERE entries.identity=?" : "SELECT payload FROM records WHERE id=COALESCE((SELECT canonical_id FROM aliases WHERE id=?),?)"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, dictionaryID ?? DictionaryIdentity.key(word: word, language: SpeechPolicy.baseLanguage(language)), -1, transient)
        if let dictionaryID { sqlite3_bind_text(statement, 2, dictionaryID, -1, transient) }
        guard sqlite3_step(statement) == SQLITE_ROW, let bytes = sqlite3_column_text(statement, 0) else { rememberMiss(key); return nil }
        let evidence = try JSONDecoder().decode(PronunciationEvidence.self, from: Data(String(cString: bytes).utf8))
        guard DictionaryIdentity.normalized(evidence.word) == DictionaryIdentity.normalized(word), SpeechPolicy.baseLanguage(evidence.language ?? "ja") == SpeechPolicy.baseLanguage(language) else { rememberMiss(key); return nil }
        if cache.count >= 256 { cache.removeAll() }
        cache[key] = evidence
        return evidence
    }
    private func rememberMiss(_ key: String) { if misses.count >= 256 { misses.removeAll() }; misses.insert(key) }
}

struct ResolvedSpeechWord: Equatable {
    var text: String
    var ipa: String?
    var status: String
}

enum PronunciationPolicy {
    static func resolve(word: String, userReading: String, evidence: PronunciationEvidence?, isUserCreated: Bool, hasDictionaryEntry: Bool) -> ResolvedSpeechWord {
        if let ipa = evidence?.verifiedIPA { return .init(text: word, ipa: ipa, status: "確認済みの発音") }
        if let reading = evidence?.verifiedReading { return .init(text: reading, ipa: nil, status: "確認済みの読み") }
        if !hasDictionaryEntry && isUserCreated && !userReading.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .init(text: userReading, ipa: nil, status: "入力した読み（辞書未確認）")
        }
        return .init(text: word, ipa: nil, status: "表記から自動読み（読み未確認）")
    }
}
