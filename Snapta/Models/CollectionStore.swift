import Foundation
import Combine

struct CardFolder: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var cardIDs: Set<UUID> = []
    var coverID: UUID?
}

struct PublicCard: Identifiable, Codable, Equatable {
    var id: UUID { entry.id }
    var entry: KarutaEntry
    var creator: String
    var language: String
    var createdAt: Date
    var saves: Int
    var allowsRemix: Bool
}

struct CardInteraction: Codable {
    enum Kind: String, Codable { case viewed, saved, skipped }
    var cardID: UUID
    var category: String
    var language: String
    var kind: Kind
    var date: Date = .now
}

/// Folder membership stores references; a saved image is stored once, regardless of folder count.
@MainActor
final class CollectionStore: ObservableObject {
    struct State: Codable {
        var folders: [CardFolder] = [CardFolder(name: "Saved")]
        var saved: [PublicCard] = []
        var interactions: [CardInteraction] = []
        var destinationID: UUID?
    }
    struct SwipeUndo {
        var card: PublicCard
        var state: State
    }
    @Published private(set) var state: State
    @Published private(set) var undo: SwipeUndo?
    @Published var error: String?
    private let url: URL
    private var writable = true

    init(url: URL? = nil) {
        self.url = url ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Snapta/collection-v1.json")
        if FileManager.default.fileExists(atPath: self.url.path) {
            do {
                state = try JSONDecoder().decode(State.self, from: Data(contentsOf: self.url))
                if state.folders.isEmpty { state.folders = [CardFolder(name: "Saved")] }
            } catch {
                state = State()
                writable = false
                self.error = "コレクションを読み込めません。保存データを保護するため、変更を停止しました。"
            }
        } else { state = State() }
    }

    var folders: [CardFolder] { state.folders }
    var savedEntries: [KarutaEntry] { state.saved.map(\.entry) }
    var destination: CardFolder { state.folders.first { $0.id == state.destinationID } ?? state.folders[0] }

    @discardableResult private func commit(_ next: State, preserveUndo: Bool = false) -> Bool {
        guard writable else { return false }
        do {
            let data = try JSONEncoder().encode(next)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            state = next
            if !preserveUndo { undo = nil }
            return true
        } catch {
            self.error = "保存できませんでした。空き容量を確認して、もう一度お試しください。"
            return false
        }
    }

    @discardableResult func createFolder(_ name: String) -> UUID? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var next = state
        let folder = CardFolder(name: trimmed)
        next.folders.append(folder)
        return commit(next) ? folder.id : nil
    }
    func rename(_ id: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = state.folders.firstIndex(where: { $0.id == id }) else { return }
        var next = state; next.folders[i].name = trimmed; commit(next)
    }
    func setCover(_ cardID: UUID, folderID: UUID) {
        guard let i = state.folders.firstIndex(where: { $0.id == folderID }), state.folders[i].cardIDs.contains(cardID) else { return }
        var next = state; next.folders[i].coverID = cardID; commit(next)
    }
    func deleteFolder(_ id: UUID) {
        // The default destination always exists. Removing a folder never deletes its cards.
        guard id != state.folders[0].id else { return }
        var next = state; next.folders.removeAll { $0.id == id }
        if next.destinationID == id { next.destinationID = nil }
        commit(next)
    }
    func reorder(from: IndexSet, to: Int) {
        // Keep Saved in the first position so default saves are stable.
        guard !from.contains(0), to > 0 else { return }
        guard from.allSatisfy({ state.folders.indices.contains($0) }), to <= state.folders.count else { return }
        var next = state
        let moved = from.sorted().map { next.folders[$0] }
        for index in from.sorted(by: >) { next.folders.remove(at: index) }
        next.folders.insert(contentsOf: moved, at: to - from.filter { $0 < to }.count)
        commit(next)
    }
    func chooseDestination(_ id: UUID) {
        guard state.folders.contains(where: { $0.id == id }) else { return }
        var next = state; next.destinationID = id; commit(next)
    }
    func add(_ ids: Set<UUID>, to folderID: UUID, movingFrom source: UUID? = nil) {
        guard let i = state.folders.firstIndex(where: { $0.id == folderID }) else { return }
        var next = state
        next.folders[i].cardIDs.formUnion(ids)
        if let source, source != folderID, let j = next.folders.firstIndex(where: { $0.id == source }) {
            next.folders[j].cardIDs.subtract(ids)
            if let cover = next.folders[j].coverID, ids.contains(cover) { next.folders[j].coverID = nil }
        }
        commit(next)
    }
    func remove(_ ids: Set<UUID>, from folderID: UUID) {
        guard let i = state.folders.firstIndex(where: { $0.id == folderID }) else { return }
        var next = state; next.folders[i].cardIDs.subtract(ids)
        if let cover = next.folders[i].coverID, ids.contains(cover) { next.folders[i].coverID = nil }
        commit(next)
    }
    @discardableResult func deleteCollected(_ ids: Set<UUID>) -> Bool {
        var next = state
        next.saved.removeAll { ids.contains($0.id) }
        for index in next.folders.indices {
            next.folders[index].cardIDs.subtract(ids)
            if let cover = next.folders[index].coverID, ids.contains(cover) { next.folders[index].coverID = nil }
        }
        return commit(next)
    }
    func view(_ card: PublicCard) {
        var next = state
        appendInteraction(card, kind: .viewed, to: &next)
        commit(next, preserveUndo: true)
    }
    @discardableResult func swipe(_ card: PublicCard, save: Bool) -> Bool {
        let previous = state
        var next = state
        if save {
            if !next.saved.contains(where: { $0.id == card.id }) { next.saved.append(card) }
            let i = next.folders.firstIndex { $0.id == destination.id } ?? 0
            next.folders[i].cardIDs.insert(card.id)
        }
        appendInteraction(card, kind: save ? .saved : .skipped, to: &next)
        guard commit(next, preserveUndo: true) else { return false }
        undo = SwipeUndo(card: card, state: previous)
        return true
    }
    @discardableResult func undoSwipe() -> UUID? {
        guard let undo, commit(undo.state) else { return nil }
        return undo.card.id
    }
    private func appendInteraction(_ card: PublicCard, kind: CardInteraction.Kind, to next: inout State) {
        next.interactions.append(.init(cardID: card.id, category: card.entry.categoryText, language: card.language, kind: kind))
        next.interactions = Array(next.interactions.suffix(2000))
    }
    func ranked(_ cards: [PublicCard], mode: String) -> [PublicCard] {
        let savedIDs = Set(state.saved.map(\.id))
        let dismissed = Set(state.interactions.filter { $0.kind != .viewed }.map(\.cardID))
        let interests = state.interactions.filter { $0.kind == .saved || $0.kind == .viewed }
        func score(_ card: PublicCard) -> Int {
            interests.reduce(0) { result, event in
                result + (event.category == card.entry.categoryText ? (event.kind == .saved ? 4 : 1) : 0)
                    + (event.language == card.language ? 1 : 0)
            }
        }
        return cards.filter { !savedIDs.contains($0.id) && !dismissed.contains($0.id) }.sorted {
            if mode == "Trending", $0.saves != $1.saves { return $0.saves > $1.saves }
            if mode == "For You", score($0) != score($1) { return score($0) > score($1) }
            if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }
    }
}
