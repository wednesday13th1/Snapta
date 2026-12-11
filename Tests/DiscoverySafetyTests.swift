import Foundation

// Minimal host fixtures: the production HTTP loader is compiled unchanged on macOS.
enum CreationMethod: String, Codable { case aiGenerated, userCreated }
struct KarutaEntry: Codable, Equatable {
    var id = UUID()
    var creationMethod: CreationMethod? = nil
    var contentReviewedAt: Date? = nil
    var publicationConsentAt: Date? = nil
    var dictionaryEntry: DictionaryWord? = nil
}
struct PublicCard: Identifiable, Equatable {
    var id: UUID { entry.id }
    var entry: KarutaEntry; var creator: String; var language: String
    var createdAt: Date; var saves: Int; var allowsRemix: Bool
}
@MainActor enum OfficialStarterDeck {
    static let cards = [PublicCard(entry: KarutaEntry(), creator: "Snapta公式", language: "日本語", createdAt: .distantPast, saves: 0, allowsRemix: true)]
}
final class ResponseFixture: URLProtocol {
    static var body = Data(); static var status = 200; static var requested: URLRequest?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requested = request
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.body); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
@main struct DiscoverySafetyTests {
    @MainActor static func main() async throws {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ResponseFixture.self]
        let service = DiscoveryService(session: URLSession(configuration: config), configuration: ["url": "https://fixture.invalid", "key": "sb_publishable_test"])
        let id = UUID().uuidString
        func row(_ extra: String) -> String { """
        {"id":"\(id)","entry":{"id":"\(id)"},"creator":"fixture","language":"日本語","created_at":"2026-12-11T00:00:00Z","saves":0,"allows_remix":true\(extra)}
        """ }
        // Unknown, rejected and non-child-suitable posts must never enter recommendations.
        for extra in ["", ",\"moderation_status\":\"pending\",\"child_suitable\":true", ",\"moderation_status\":\"approved\",\"child_suitable\":false"] {
            ResponseFixture.body = Data(("[" + row(extra) + "]").utf8); await service.load()
            precondition(service.cards == OfficialStarterDeck.cards)
        }
        ResponseFixture.body = Data(("[" + row(",\"moderation_status\":\"approved\",\"child_suitable\":true") + "]").utf8)
        await service.load(); precondition(service.cards.count == 2)
        let query = URLComponents(url: ResponseFixture.requested!.url!, resolvingAgainstBaseURL: false)!.queryItems!
        precondition(query.contains { $0.name == "moderation_status" && $0.value == "eq.approved" })
        precondition(query.contains { $0.name == "child_suitable" && $0.value == "eq.true" })
        ResponseFixture.status = 400 // Missing moderation columns/server error: safe official fallback.
        await service.load(); precondition(service.cards == OfficialStarterDeck.cards && service.message != nil)
        print("Discovery: missing/pending/unsafe moderation rejected, approved admitted, query contract and failure fallback passed (HTTP fixtures)")
    }
}
