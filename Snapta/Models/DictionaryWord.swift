import Foundation

/// Shared JSON contract. Optional metadata remains optional; absence never implies verification.
struct DictionaryWord: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let word: String
    var reading: String?
    var readingCandidates: [String]?
    var language: String?
    var definition: String?
    var category: String?
    var categoryStatus: String?
    var releaseApproved: Bool?
    var tags: [String]?
    var difficulty: Int?
    var relatedWords: [String]?
    var visualFeatures: [String]?
    var imageKeywords: [String]?
    var discoveryHint: String?
    var photographable: Bool?
    var imageCandidates: [JSONMetadata]?
    var imageStatus: String?
    var sourceStatus: String?
    var source: JSONMetadata?
    var license: JSONMetadata?
    var licenseURL: String?

    var searchText: String {
        ([word, reading, definition, category].compactMap { $0 } + (tags ?? []) + (relatedWords ?? [])).joined(separator: " ")
    }
    var visualText: String { ([word, definition].compactMap { $0 } + (visualFeatures ?? []) + (imageKeywords ?? [])).joined(separator: " ") }
    var meaningIsVerified: Bool { sourceStatus == "verified" }
    var attributionText: String {
        var parts: [String] = []
        if case .object(let metadata) = source {
            if case .string(let name) = metadata["name"] { parts.append("出典: " + name) }
            if case .string(let url) = metadata["url"] { parts.append(url) }
        } else if case .string(let value) = source { parts.append("出典: " + value) }
        if case .string(let value) = license { parts.append("利用条件: " + value) }
        if let licenseURL { parts.append(licenseURL) }
        return parts.joined(separator: "\n")
    }
}

/// Retains source/license/candidate metadata without assuming that future datasets use strings.
indirect enum JSONMetadata: Codable, Equatable, Sendable {
    case string(String), number(Double), bool(Bool), array([JSONMetadata]), object([String: JSONMetadata]), null
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode([String: JSONMetadata].self) { self = .object(v) }
        else { self = .array(try c.decode([JSONMetadata].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
}

enum CardCreationMethod: String, Codable, Sendable {
    case aiGenerated, userCreated, selfDiscovered, official
    var title: String {
        switch self {
        case .aiGenerated: "AI作成"
        case .userCreated: "ユーザー作成"
        case .selfDiscovered: "自分で発見"
        case .official: "公式"
        }
    }
}

struct CardImageAssessment: Codable, Equatable, Sendable {
    var method: String
    var modelID: String?
    var similarity: Double?
    var decision: String
    var userConfirmed: Bool
    var sourceCardID: UUID?
}

enum DictionaryIdentity {
    static func normalized(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "ja_JP"))
            .filter { !$0.isWhitespace && !$0.isPunctuation }
    }
    static func key(word: String, language: String?) -> String {
        let language = language == "日本語" ? "ja" : language == "English" ? "en" : language ?? "ja"
        return language.lowercased() + ":" + normalized(word)
    }
}

struct PhotoAssessment: Sendable {
    enum Tier: String, Sendable { case automatic, candidate, discovery }
    var method: String
    var modelID: String?
    var similarity: Double?
    var tier: Tier
    var message: String
    var record: CardImageAssessment {
        .init(method: method, modelID: modelID, similarity: similarity, decision: tier.rawValue, userConfirmed: false)
    }
}

