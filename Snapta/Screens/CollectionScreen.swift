import SwiftUI

struct CollectionScreen: View {
    @ObservedObject var flow: LearningFlow
    @ObservedObject var store: CollectionStore
    var discover: () -> Void = {}
    @Environment(\.openSpeechSettings) private var openSpeechSettings
    @Environment(\.openControlsHelp) private var openControlsHelp
    @State private var showsSearch = false
    @State private var cardFilter = "すべて"
    @State private var showsGeneration = false
    @State private var selectingFolders = false
    @State private var folderID: UUID?
    @State private var search = ""
    @State private var selected: Set<UUID> = []
    @State private var selecting = false
    @State private var folderSelection: Set<UUID> = []
    @State private var name = ""
    @State private var naming = false
    @State private var renaming: UUID?
    @State private var detail: KarutaEntry?
    @State private var showNotebook = false
    @State private var showGame = false
    @State private var gameCards: [KarutaEntry] = []
    @State private var destination = false
    @State private var moving = false
    @State private var addingCards = false

    private var allCards: [KarutaEntry] {
        var ids = Set<UUID>()
        return (flow.entries.filter { $0.isUserCreated || $0.isLearned } + store.savedEntries)
            .filter { ids.insert($0.id).inserted }
    }
    private let allCardsID = UUID(uuidString: "53544152-5441-4000-9000-000000000001")!
    private var currentFolder: CardFolder? {
        if folderID == allCardsID { return CardFolder(id: allCardsID, name: "すべて", cardIDs: Set(allCards.map(\.id))) }
        return store.folders.first { $0.id == folderID }
    }
    private var visibleCards: [KarutaEntry] {
        allCards.filter {
            (currentFolder == nil || currentFolder!.cardIDs.contains($0.id)) &&
            (cardFilter == "すべて" || (cardFilter == "完成済み" ? $0.isLearned : $0.needsDiscovery)) &&
            (search.isEmpty || "\($0.word) \($0.reading) \($0.meaningText)".localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        NavigationStack {
            JapaneseBackground {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            if folderID != nil {
                                Button { folderID = nil; search = ""; selected = []; selecting = false; showsSearch = false; cardFilter = "すべて" } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("コレクションに戻る")
                            }
                            ScreenHeader(title: currentFolder.map { UICopy.folder($0.name) } ?? "カード")
                            if let folder = currentFolder {
                                ShareLink(item: shareText(folder)) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }.accessibilityLabel("フォルダを共有")
                                Menu {
                                    if folder.id != allCardsID {
                                        Button("名前", systemImage: "pencil") { renaming = folder.id; name = folder.name; naming = true }
                                        Button("削除", systemImage: "trash", role: .destructive) { store.deleteFolder(folder.id); folderID = nil }
                                    }
                                    Button("関連カード", systemImage: "sparkles") { showsGeneration = true }
                                    Button("選択", systemImage: "checkmark.circle") { selecting = true }
                                    Button("単語帳", systemImage: "book.closed") { showNotebook = true }
                                    Button("音声", systemImage: "speaker.wave.2") { openSpeechSettings(visibleCards.first) }
                                    Button("操作ガイド", systemImage: "questionmark.circle", action: openControlsHelp)
                                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }.accessibilityLabel("フォルダの操作")
                            } else {
                                Menu {
                                    Button("単語帳", systemImage: "book.closed") { showNotebook = true }
                                    Button("音声", systemImage: "speaker.wave.2") { openSpeechSettings(nil) }
                                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }.accessibilityLabel("その他")
                            }
                            Button { if currentFolder == nil { renaming = nil; name = ""; naming = true } else if folderID == allCardsID { discover() } else { addingCards = true } } label: { Image(systemName: "plus").frame(width: 44, height: 44) }.accessibilityLabel(currentFolder == nil ? "フォルダを作成" : "追加")
                        }
                        if folderID == nil { foldersSection }
                        if currentFolder != nil {
                            HStack {
                                Text("\(folderCards.count)枚").font(.subheadline)
                                Spacer()
                                Button { showsSearch.toggle() } label: { Image(systemName: "magnifyingglass").frame(width: 44, height: 44) }.accessibilityLabel("フォルダ内を検索")
                                if selecting { Button("完了") { selecting = false; selected = [] }.frame(minHeight: 44) }
                            }
                            if !folderPlayable.isEmpty {
                                PrimaryButton("あそぶ", icon: "play.fill") { play(folderPlayable) }
                                    .disabled(folderPlayable.count < KarutaGameViewModel.minimumCardCount)
                                    .accessibilityHint("2枚以上で遊べます")
                            }
                            Picker("カードの状態", selection: $cardFilter) {
                                ForEach(["すべて", "完成済み", "探してみよう"], id: \.self) { Text(UICopy.cardFilter($0)).tag($0) }
                            }.pickerStyle(.segmented).frame(minHeight: 44)
                            if showsSearch { TextField("フォルダ内の単語を検索", text: $search).textFieldStyle(.roundedBorder).frame(minHeight: 44) }
                        if selecting { selectionActions }
                        if visibleCards.isEmpty {
                            PaperPanel {
                                VStack(spacing: 12) {
                                    Text(!search.isEmpty ? "見つかりません" : cardFilter == "すべて" ? "カードはありません" : "該当なし")
                                    if search.isEmpty { Button("探す", systemImage: "magnifyingglass", action: discover).frame(minHeight: 44) }
                                }
                            }
                        } else {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                                ForEach(visibleCards) { entry in cardTile(entry) }
                            }
                        }
                        }
                    }.padding(20).frame(maxWidth: SnaptaSpacing.maxContentWidth).frame(maxWidth: .infinity)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showNotebook) {
                NavigationStack { JapaneseBackground { NotebookScreen(flow: flow) }
                    .toolbar { ToolbarItem(placement: .confirmationAction) { IconAction("閉じる", systemImage: "xmark") { showNotebook = false } } } }
            }
            .sheet(isPresented: $showsGeneration) {
                AIKarutaCreationScreen(flow: flow, store: store, folderID: folderID == allCardsID ? nil : folderID, close: { showsGeneration = false })
            }
            .sheet(item: $detail) { entry in
                if entry.dictionaryEntry != nil || (entry.needsDiscovery && store.savedEntries.contains(where: { $0.id == entry.id })) {
                    GeneratedCardEditor(entry: entry) { store.updateSavedEntry($0) }
                } else if flow.entries.contains(where: { $0.id == entry.id }) {
                    WordDetailScreen(flow: flow, entryID: entry.id, close: { detail = nil })
                } else {
                    NavigationStack {
                        JapaneseBackground { ScrollView { PaperPanel { WordMeaningContent(entry: entry) }.padding(20) } }
                            .navigationTitle("詳細").navigationBarTitleDisplayMode(.inline)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { IconAction("閉じる", systemImage: "xmark") { detail = nil } } }
                    }
                }
            }
            .sheet(isPresented: $addingCards) { addCardsSheet }
            .fullScreenCover(isPresented: $showGame) {
                JapaneseBackground {
                    VStack {
                        HStack { Spacer(); IconAction("閉じる", systemImage: "xmark") { showGame = false } }.padding()
                        QuizScreen(flow: flow, entries: gameCards, collection: store, onFinish: { showGame = false })
                    }
                }
            }
            .alert(renaming == nil ? "フォルダ" : "名前", isPresented: $naming) {
                TextField("名前", text: $name)
                Button("保存") {
                    if let renaming { store.rename(renaming, name: name) } else { store.createFolder(name) }
                }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("やめる", role: .cancel) {}
            }
            .confirmationDialog(moving ? "移動先" : "追加先", isPresented: $destination, titleVisibility: .visible) {
                ForEach(store.folders) { folder in
                    Button(UICopy.folder(folder.name)) {
                        store.add(selected, to: folder.id, movingFrom: moving && folderID != allCardsID ? folderID : nil)
                        selected = []; selecting = false
                    }
                }
            }
        }.tint(SnaptaTheme.indigo)
    }

    private var folderPlayable: [KarutaEntry] { folderCards.filter(\.isLearned) }
    private var folderCards: [KarutaEntry] { allCards.filter { currentFolder?.cardIDs.contains($0.id) == true } }
    private func shareText(_ folder: CardFolder) -> String {
        folder.name + "\n" + allCards.filter { folder.cardIDs.contains($0.id) }.map(\.sharingText).joined(separator: "\n")
    }
    private var foldersSection: some View {
        VStack(spacing: 16) {
            if allCards.isEmpty { Button("探す", systemImage: "magnifyingglass", action: discover).frame(minHeight: 44) }
            if selectingFolders {
                HStack {
                    Button("完了") { selectingFolders = false; folderSelection = [] }.frame(minHeight: 44)
                    ShareLink(item: store.folders.filter { folderSelection.contains($0.id) }.map(shareText).joined(separator: "\n\n")) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }.accessibilityLabel("選んだフォルダを共有").disabled(folderSelection.isEmpty)
                    Button("削除", role: .destructive) {
                        for id in folderSelection { store.deleteFolder(id) }; folderSelection = []; selectingFolders = false
                    }.frame(minHeight: 44).disabled(folderSelection.isEmpty || folderSelection == [store.folders[0].id])
                    Spacer()
                    Button("混合かるた", systemImage: "play.fill") {
                        play(selectedFolderCards)
                    }.disabled(selectedFolderCards.count < KarutaGameViewModel.minimumCardCount)
                }.frame(minHeight: 44)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                Button { folderID = allCardsID; selected = []; search = "" } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        if let entry = allCards.first {
                            KarutaCardView(entry: entry, border: SnaptaTheme.moss).frame(height: 190).accessibilityHidden(true)
                        } else { Image(systemName: "rectangle.stack").font(.largeTitle).frame(maxWidth: .infinity).frame(height: 190).background(SnaptaTheme.paperLight) }
                        Text("すべて").font(.headline)
                        Text("\(allCards.count)枚").font(.caption)
                    }.foregroundStyle(SnaptaTheme.ink)
                }.buttonStyle(.plain)
                ForEach(Array(store.folders.enumerated()), id: \.element.id) { index, folder in
                    Button {
                        if selectingFolders {
                            if folderSelection.contains(folder.id) { folderSelection.remove(folder.id) } else { folderSelection.insert(folder.id) }
                        } else { folderID = folder.id; selected = []; search = "" }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            if let entry = cover(for: folder) {
                                KarutaCardView(entry: entry, border: SnaptaTheme.moss).frame(height: 190).accessibilityHidden(true)
                            } else {
                                Image(systemName: "folder").font(.largeTitle).frame(maxWidth: .infinity).frame(height: 190).background(SnaptaTheme.paperLight)
                            }
                            Text(UICopy.folder(folder.name)).font(.headline)
                            Text("\(allCards.filter { folder.cardIDs.contains($0.id) }.count)枚").font(.caption)
                        }.foregroundStyle(SnaptaTheme.ink)
                            .overlay(alignment: .topTrailing) {
                                if selectingFolders { Image(systemName: folderSelection.contains(folder.id) ? "checkmark.circle.fill" : "circle").padding(12).background(SnaptaTheme.paperLight, in: Circle()) }
                            }
                    }.buttonStyle(.plain)
                        .accessibilityLabel("\(UICopy.folder(folder.name))、\(allCards.filter { folder.cardIDs.contains($0.id) }.count)枚")
                        .contextMenu {
                            Button("名前", systemImage: "pencil") { renaming = folder.id; name = folder.name; naming = true }
                            ShareLink(item: shareText(folder)) { Label("共有", systemImage: "square.and.arrow.up") }
                            Button("複数選択", systemImage: "checkmark.circle") { selectingFolders = true; folderSelection = [folder.id] }
                            if index > 1 { Button("上へ", systemImage: "arrow.up") { store.reorder(from: IndexSet(integer: index), to: index - 1) } }
                            if index > 0 && index < store.folders.count - 1 { Button("下へ", systemImage: "arrow.down") { store.reorder(from: IndexSet(integer: index), to: index + 2) } }
                            if index > 0 { Button("削除", systemImage: "trash", role: .destructive) { store.deleteFolder(folder.id) } }
                        }
                }
            }
        }
    }
    private var selectedFolderCards: [KarutaEntry] {
        let ids = store.folders.filter { folderSelection.contains($0.id) }.reduce(into: Set<UUID>()) { $0.formUnion($1.cardIDs) }
        return allCards.filter { ids.contains($0.id) && $0.isLearned }
    }
    private var selectionActions: some View {
        HStack {
            Text("\(selected.count)枚").font(.caption)
            Button("追加") { moving = false; destination = true }.disabled(selected.isEmpty)
            if let folderID, folderID != allCardsID {
                Button("移動") { moving = true; destination = true }.disabled(selected.isEmpty)
                Button("外す", role: .destructive) { store.remove(selected, from: folderID); selected = [] }.disabled(selected.isEmpty)
            } else {
                Button("削除", role: .destructive) { delete(selected); selected = [] }.disabled(selected.isEmpty)
            }
        }.buttonStyle(.bordered).controlSize(.large)
    }
    private func cardTile(_ entry: KarutaEntry) -> some View {
        Button {
            if selecting {
                if selected.contains(entry.id) { selected.remove(entry.id) } else { selected.insert(entry.id) }
            } else {
                if let saved = store.state.saved.first(where: { $0.id == entry.id }) { store.view(saved) }
                detail = entry
            }
        } label: {
            DiscoveryWordCard(entry: entry).frame(height: 225)
                .overlay(alignment: .topTrailing) {
                    if selecting { Image(systemName: selected.contains(entry.id) ? "checkmark.circle.fill" : "circle").padding(8).background(SnaptaTheme.paperLight, in: Circle()) }
                }
        }.buttonStyle(.plain)
            .accessibilityLabel("\(entry.word)\(selected.contains(entry.id) ? "、選択中" : "")")
            .contextMenu {
                ShareLink(item: entry.sharingText) { Label("共有", systemImage: "square.and.arrow.up") }
                Button("複数選択", systemImage: "checkmark.circle") { selecting = true; selected = [entry.id] }
                Button("追加", systemImage: "folder.badge.plus") { selected = [entry.id]; moving = false; destination = true }
                if let folderID, folderID != allCardsID {
                    Button("移動", systemImage: "folder") { selected = [entry.id]; moving = true; destination = true }
                    Button("カバー", systemImage: "photo") { store.setCover(entry.id, folderID: folderID) }
                    Button("外す", systemImage: "minus.circle", role: .destructive) { store.remove([entry.id], from: folderID) }
                } else {
                    Button("削除", systemImage: "trash", role: .destructive) { delete([entry.id]) }
                }
            }
    }
    private func cover(for folder: CardFolder) -> KarutaEntry? {
        allCards.first { $0.id == folder.coverID } ?? allCards.first { folder.cardIDs.contains($0.id) }
    }
    private var addCardsSheet: some View {
        NavigationStack {
            List {
                Button("探す", systemImage: "sparkle.magnifyingglass") { addingCards = false; discover() }.frame(minHeight: 44)
                ForEach(allCards) { entry in
                Button {
                    guard let folderID else { return }
                    store.add([entry.id], to: folderID)
                } label: {
                    HStack {
                        Text(entry.word); Spacer()
                        if currentFolder?.cardIDs.contains(entry.id) == true { Image(systemName: "checkmark") }
                    }
                }
            }
            }.navigationTitle("追加")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完了") { addingCards = false } } }
        }.tint(SnaptaTheme.indigo)
    }
    private func delete(_ ids: Set<UUID>) {
        guard store.deleteCollected(ids) else { return }
        for id in ids where flow.entries.contains(where: { $0.id == id }) { flow.deleteRecord(id: id) }
    }
    private func play(_ cards: [KarutaEntry]) {
        let complete = cards.filter(\.isLearned)
        guard complete.count >= KarutaGameViewModel.minimumCardCount else { return }
        gameCards = complete; showGame = true
    }
}

#if DEBUG
extension CollectionScreen {
    static func copyReview(flow: LearningFlow, store: CollectionStore, folder: Bool) -> Self {
        var view = Self(flow: flow, store: store)
        if folder { view._folderID = State(initialValue: store.destination.id) }
        return view
    }
}
#endif
