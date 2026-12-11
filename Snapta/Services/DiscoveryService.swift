import Foundation
import Combine

/// Only the publishable key belongs in the app. Never configure a service-role key here.
@MainActor
final class DiscoveryService: ObservableObject {
    @Published private(set) var cards: [PublicCard] = OfficialStarterDeck.cards
    @Published private(set) var loading = false
    @Published private(set) var message: String?

    private let session: URLSession
    private let configuration: [String: String]?
    init(session: URLSession = .shared, configuration: [String: String]? = nil) {
        self.session = session; self.configuration = configuration
    }
    func load() async {
        guard !loading else { return }
        message = nil
        guard let raw = (configuration?["url"] ?? (Bundle.main.object(forInfoDictionaryKey: "SNAPTA_SUPABASE_URL") as? String)),
              let base = URL(string: raw), base.scheme == "https",
              let key = (configuration?["key"] ?? (Bundle.main.object(forInfoDictionaryKey: "SNAPTA_SUPABASE_PUBLISHABLE_KEY") as? String)),
              !key.isEmpty, key.hasPrefix("sb_publishable_") else {
            message = "公開カードは準備中です。公式カードで遊べます。"
            return
        }
        loading = true
        defer { loading = false }
        do {
            var components = URLComponents(url: base.appendingPathComponent("rest/v1/cards"), resolvingAgainstBaseURL: false)!
            components.queryItems = [
                .init(name: "select", value: "id,entry,creator,language,created_at,saves,allows_remix,moderation_status,child_suitable"),
                .init(name: "visibility", value: "eq.public"),
                .init(name: "moderation_status", value: "eq.approved"),
                .init(name: "child_suitable", value: "eq.true"),
                .init(name: "order", value: "created_at.desc,id.asc"),
                .init(name: "limit", value: "100")
            ]
            var request = URLRequest(url: components.url!, timeoutInterval: 20)
            request.setValue(key, forHTTPHeaderField: "apikey")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            decoder.dateDecodingStrategy = .custom { decoder in
                let value = try decoder.singleValueContainer().decode(String.self)
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let date = formatter.date(from: value) { return date }
                formatter.formatOptions = [.withInternetDateTime]
                guard let date = formatter.date(from: value) else { throw URLError(.cannotParseResponse) }
                return date
            }
            let rows = try decoder.decode([Row].self, from: data)
            let published = rows.filter { $0.moderationStatus == "approved" && $0.childSuitable == true }.map { row in
                var entry = row.entry; entry.id = row.id
                return PublicCard(entry: entry, creator: row.creator, language: row.language,
                                  createdAt: row.createdAt, saves: row.saves, allowsRemix: row.allowsRemix)
            }
            let officialIDs = Set(OfficialStarterDeck.cards.map(\.id))
            cards = OfficialStarterDeck.cards + published.filter {
                !officialIDs.contains($0.id) && ($0.entry.creationMethod != .aiGenerated || ($0.entry.contentReviewedAt != nil && $0.entry.publicationConsentAt != nil && $0.entry.dictionaryEntry?.releaseApproved != false))
            }
            message = published.isEmpty ? "公開カードはまだありません。公式カードで遊べます。" : nil
        } catch {
            cards = OfficialStarterDeck.cards
            message = "公開カードを読み込めませんでした。通信を確認して再読み込みしてください。"
        }
    }
    private struct Row: Decodable {
        var id: UUID
        var entry: KarutaEntry
        var creator: String
        var language: String
        var createdAt: Date
        var saves: Int
        var allowsRemix: Bool
        var moderationStatus: String?
        var childSuitable: Bool?
    }
}
