#if DEBUG
import SwiftUI

/// Only reachable in the separate QA bundle with SNAPTA_COPY_REVIEW=1. No normal-user storage is reset.
struct CopyReviewHost: View {
    static let routes = ["discover", "collection-empty", "collection", "folder", "notebook-list", "notebook-cards", "word-detail", "word-edit", "add-choice", "create-photo", "create-word", "create-meaning", "create-preview", "today", "home", "learn-meaning", "learn-photo", "camera", "saved", "ai-theme", "ai-photo", "ai-folder", "ai-review", "ai-end", "ai-empty", "discovery-card", "photo-confirm", "speech", "tutorial", "game", "result", "flashcard", "dictionary", "word-library", "play-hub", "legacy-create", "save-failure"]
    @StateObject private var flow: LearningFlow
    @StateObject private var emptyFlow: LearningFlow
    @StateObject private var store: CollectionStore
    @StateObject private var failedFlow: LearningFlow
    @StateObject private var emptyStore: CollectionStore
    @State private var route: Route?
    @State private var tab: AppTab = .home
    @State private var add = false
    private let word: DictionaryWord
    private let discovery: KarutaEntry
    struct Route: Identifiable { var id: String }
    init() {
        let progress = DailyProgressManager(defaults: UserDefaults(suiteName: "com.snapta.uiqa.copyreview")!)
        let flow = LearningFlow(dailyProgress: progress)
        var entries = Array(OfficialStarterDeck.cards.prefix(2)).map(\.entry)
        for i in entries.indices { entries[i].isUserCreated = true; entries[i].learnedAt = .distantPast }
        flow.entries = entries; flow.currentEntryID = entries[0].id
        _flow = StateObject(wrappedValue: flow)
        let empty = LearningFlow(dailyProgress: progress); empty.entries = LearningFlow.starterEntries; empty.currentEntryID = empty.entries[0].id
        _emptyFlow = StateObject(wrappedValue: empty)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("copy-review-" + UUID().uuidString)
        let store = CollectionStore(url: root.appendingPathComponent("collection.json"))
        _ = store.saveBatch(Array(OfficialStarterDeck.cards.prefix(2)), folderID: store.destination.id, folderName: "Saved")
        _store = StateObject(wrappedValue: store)
        let blocker = root.appendingPathComponent("blocked")
        try? Data("test-only blocker".utf8).write(to: blocker)
        _failedFlow = StateObject(wrappedValue: LearningFlow(dailyProgress: progress, storageURL: blocker.appendingPathComponent("entries.json"), defaults: UserDefaults(suiteName: "com.snapta.uiqa.copyreview")!))
        _emptyStore = StateObject(wrappedValue: CollectionStore(url: root.appendingPathComponent("empty.json")))
        let data = try! Data(contentsOf: Bundle.main.url(forResource: "snapta_coreml_seed", withExtension: "json")!)
        let word = try! JSONDecoder().decode([DictionaryWord].self, from: data)[0]; self.word = word
        discovery = KarutaEntry(id: UUID(uuidString: "00000000-0000-4000-8000-000000000123")!, word: word.word, reading: word.reading ?? "", imageTitle: "探してみよう", symbol: "camera", isUserCreated: true, meaning: word.definition, category: word.category, dictionaryEntry: word, creationMethod: .aiGenerated)
    }
    var body: some View {
        NavigationStack {
            ScrollView { VStack { ForEach(Self.routes, id: \.self) { name in
                Button(name) { route = Route(id: name) }.frame(minHeight: 44).accessibilityIdentifier("review.route." + name)
            } } }.navigationTitle("Copy review")
        }
        .fullScreenCover(item: $route) { route in
            JapaneseBackground {
                VStack(spacing: 0) {
                    HStack { Spacer(); IconAction("検証を閉じる", systemImage: "xmark") { self.route = nil }.accessibilityIdentifier("review.close") }.padding(.horizontal, 20)
                    screen(route.id).frame(maxWidth: .infinity, maxHeight: .infinity)
                    if ["discover", "collection-empty", "collection", "folder", "home"].contains(route.id) { BottomNavigation(selected: $tab, showAdd: $add) }
                }.accessibilityElement(children: .contain).accessibilityIdentifier("review.screen")
            }.tint(SnaptaTheme.indigo)
        }
    }
    @ViewBuilder private func screen(_ route: String) -> some View {
        switch route {
        case "discover": DiscoveryScreen(store: emptyStore)
        case "collection-empty": CollectionScreen(flow: emptyFlow, store: emptyStore)
        case "collection": CollectionScreen(flow: flow, store: store)
        case "folder": CollectionScreen.copyReview(flow: flow, store: store, folder: true)
        case "notebook-list", "notebook-cards": NotebookScreen.copyReview(flow: flow, cards: route == "notebook-cards")
        case "word-detail": WordDetailScreen(flow: flow, entryID: flow.currentEntryID, close: {})
        case "word-edit": copyReviewEdit(flow: flow, entry: flow.currentEntry)
        case "add-choice": AddEntryScreen(flow: flow, store: store, close: {}, didAdd: {})
        case "create-photo", "create-word", "create-meaning", "create-preview": AddWordFlowScreen.copyReview(flow: flow, step: ["create-photo":1, "create-word":2, "create-meaning":3, "create-preview":4][route]!, entry: flow.currentEntry)
        case "today": TodayWordScreen(flow: emptyFlow)
        case "home": HomeTabScreen(flow: emptyFlow, openKaruta: {}, openNotebook: {}, startLearning: {})
        case "learn-meaning", "learn-photo": HomeLearningFlowScreen.copyReview(flow: flow, photo: route == "learn-photo")
        case "camera": CameraScreen(flow: emptyFlow)
        case "saved": SavedScreen(flow: flow)
        case "ai-theme", "ai-photo", "ai-folder", "ai-review", "ai-end", "ai-empty": AIKarutaCreationScreen.copyReview(flow: flow, store: store, kind: route, word: word, entry: discovery)
        case "discovery-card": GeneratedCardEditor(entry: discovery, save: { _ in true })
        case "photo-confirm": GeneratedCardEditor.copyReview(entry: discovery, photo: flow.currentEntry.image)
        case "speech": SpeechSettingsScreen(entry: flow.currentEntry)
        case "tutorial": ControlsTutorial(close: {})
        case "game": QuizScreen(flow: flow, entries: flow.entries, onFinish: {})
        case "result": copyReviewResult(entries: flow.entries)
        case "flashcard": FlashcardScreen(flow: flow)
        case "save-failure": AddWordFlowScreen.copyReview(flow: failedFlow, step: 4, entry: flow.currentEntry)
        case "word-library": WordLibraryScreen(flow: emptyFlow)
        case "play-hub": PlayHubScreen(flow: emptyFlow, start: {}, openNotebook: {}, startLearning: {})
        case "legacy-create": copyReviewLegacyCreate(flow: flow)
        case "dictionary": ScrollView { PaperPanel { DictionaryInfoView(entry: discovery) }.padding(20) }
        default: EmptyView()
        }
    }
}
#endif
