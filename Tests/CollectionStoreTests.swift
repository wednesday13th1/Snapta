import Foundation

// A platform-independent card fixture; the production CollectionStore is compiled unchanged.
struct KarutaEntry: Codable, Equatable, Identifiable {
    var id = UUID()
    var word: String
    var category: String?
    var categoryText: String { category ?? "理科" }
}

@main
struct CollectionStoreTests {
    @MainActor static func main() throws {
        // Keep the game's existing UserDefaults history isolated from a developer's real history.
        let historyKey = "snapta.karuta.reactions.v1"
        let previousHistory = UserDefaults.standard.data(forKey: historyKey)
        defer {
            if let previousHistory { UserDefaults.standard.set(previousHistory, forKey: historyKey) }
            else { UserDefaults.standard.removeObject(forKey: historyKey) }
        }
        verifyKarutaRegression()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("snapta-tests-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("collection.json")
        let store = CollectionStore(url: url)
        let originalSavedID = store.destination.id
        let card = PublicCard(entry: .init(word: "反射", category: "理科"), creator: "Author", language: "ja", createdAt: .now, saves: 1, allowsRemix: false)
        precondition(store.swipe(card, save: true))
        precondition(store.state.saved.count == 1 && store.destination.cardIDs.contains(card.id))
        precondition(store.undoSwipe() == card.id)
        precondition(store.state.saved.isEmpty && store.destination.cardIDs.isEmpty)
        precondition(store.state.interactions.isEmpty)
        let second = store.createFolder("自然")!
        store.chooseDestination(second)
        precondition(store.swipe(card, save: true))
        store.add([card.id], to: originalSavedID)
        precondition(store.state.saved.count == 1, "Multiple folders must not duplicate a card")
        store.setCover(card.id, folderID: second)
        let reloaded = CollectionStore(url: url)
        precondition(reloaded.destination.id == second)
        precondition(reloaded.state.saved == [card])
        precondition(reloaded.folders.first { $0.id == second }?.coverID == card.id)
        store.add([card.id], to: originalSavedID, movingFrom: second)
        precondition(store.folders.first { $0.id == second }!.cardIDs.isEmpty)
        precondition(store.folders.first { $0.id == second }!.coverID == nil)
        store.remove([card.id], from: originalSavedID)
        precondition(store.state.saved.count == 1, "Removing membership must keep the collected card")
        store.rename(second, name: "  Nature  ")
        precondition(store.folders.first { $0.id == second }?.name == "Nature")
        precondition(store.createFolder("   ") == nil)
        store.deleteFolder(second)
        precondition(store.destination.id == originalSavedID)
        store.deleteFolder(originalSavedID)
        precondition(store.folders.count == 1)
        let third = store.createFolder("3")!
        let fourth = store.createFolder("4")!
        store.reorder(from: IndexSet(integer: 2), to: 1)
        precondition(store.folders.map(\.id) == [originalSavedID, fourth, third])
        store.reorder(from: IndexSet(integer: 0), to: 2)
        precondition(store.folders.first!.id == originalSavedID)
        let fresh = CollectionStore(url: root.appendingPathComponent("ranking.json"))
        precondition(fresh.swipe(card, save: false))
        precondition(fresh.ranked([card], mode: "For You").isEmpty)
        precondition(fresh.undoSwipe() == card.id)
        precondition(fresh.ranked([card], mode: "For You").count == 1)
        let science = PublicCard(entry: .init(word: "蒸発", category: "理科"), creator: "B", language: "ja", createdAt: .distantPast, saves: 1, allowsRemix: true)
        let culture = PublicCard(entry: .init(word: "文化", category: "文化"), creator: "C", language: "en", createdAt: .now, saves: 10, allowsRemix: false)
        fresh.view(card)
        precondition(fresh.ranked([culture, science], mode: "For You").first!.id == science.id)
        precondition(fresh.ranked([science, culture], mode: "Trending").first!.id == culture.id)
        precondition(fresh.ranked([science, culture], mode: "New").first!.id == culture.id)
        precondition(fresh.swipe(card, save: true))
        fresh.add([card.id], to: fresh.createFolder("More")!)
        precondition(fresh.deleteCollected([card.id]))
        precondition(fresh.state.saved.isEmpty && fresh.folders.allSatisfy { !$0.cardIDs.contains(card.id) })
        // A failed write must not show a saved card or advance the feed.
        let blockingFile = root.appendingPathComponent("not-a-directory")
        try Data("blocked".utf8).write(to: blockingFile)
        let failing = CollectionStore(url: blockingFile.appendingPathComponent("collection.json"))
        precondition(!failing.swipe(card, save: true))
        precondition(failing.state.saved.isEmpty && failing.undo == nil && failing.error != nil)
        let corrupt = root.appendingPathComponent("corrupt.json")
        let corruptBytes = Data("{broken".utf8)
        try corruptBytes.write(to: corrupt)
        let protected = CollectionStore(url: corrupt)
        precondition(protected.error != nil && protected.createFolder("Must not overwrite") == nil)
        let preservedBytes = try Data(contentsOf: corrupt)
        precondition(preservedBytes == corruptBytes)
        print("CollectionStore: persistence, deduplication, undo, membership, covers, ranking, failure recovery passed")
    }
}
