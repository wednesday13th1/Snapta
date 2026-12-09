import Foundation

/// Only the publishable key belongs in the app. Never configure a service-role key here.
@MainActor
final class DiscoveryService: ObservableObject {
    @Published private(set) var cards: [PublicCard] = []
    @Published private(set) var loading = false
    @Published private(set) var message: String?

    func load() async {
        guard !loading else { return }
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "SNAPTA_SUPABASE_URL") as? String,
              let base = URL(string: raw), base.scheme == "https",
              let key = Bundle.main.object(forInfoDictionaryKey: "SNAPTA_SUPABASE_PUBLISHABLE_KEY") as? String,
              !key.isEmpty, key.hasPrefix("sb_publishable_") else {
            message = "公開カードは準備中です。自分で見つけた言葉は、追加から集められます。"
            return
        }
        loading = true
        defer { loading = false }
        do {
            var components = URLComponents(url: base.appendingPathComponent("rest/v1/cards"), resolvingAgainstBaseURL: false)!
            components.queryItems = [
                .init(name: "select", value: "id,entry,creator,language,created_at,saves,allows_remix"),
                .init(name: "visibility", value: "eq.public"),
                .init(name: "order", value: "created_at.desc,id.asc"),
                .init(name: "limit", value: "100")
            ]
            var request = URLRequest(url: components.url!, timeoutInterval: 20)
            request.setValue(key, forHTTPHeaderField: "apikey")
            let (data, response) = try await URLSession.shared.data(for: request)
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
            cards = rows.map { row in
                var entry = row.entry; entry.id = row.id
                return PublicCard(entry: entry, creator: row.creator, language: row.language,
                                  createdAt: row.createdAt, saves: row.saves, allowsRemix: row.allowsRemix)
            }
            message = cards.isEmpty ? "公開されたカードはまだありません。" : nil
        } catch {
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
    }
}
