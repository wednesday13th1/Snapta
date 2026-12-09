import SwiftUI

struct CollectionScreen: View {
    @ObservedObject var flow: LearningFlow
    @ObservedObject var store: CollectionStore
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
    private var currentFolder: CardFolder? { store.folders.first { $0.id == folderID } }
    private var visibleCards: [KarutaEntry] {
        allCards.filter {
            (currentFolder == nil || currentFolder!.cardIDs.contains($0.id)) &&
            (search.isEmpty || "\($0.word) \($0.reading) \($0.meaningText)".localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        NavigationStack {
            JapaneseBackground {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ScreenHeader(title: currentFolder?.name ?? "Collection", subtitle: "集めた言葉が、そのままかるたに。")
                        if folderID == nil { foldersSection }
                        HStack {
                            TextField("フォルダ内の単語を検索", text: $search).textFieldStyle(.roundedBorder)
                            Button(selecting ? "完了" : "選択") { selecting.toggle(); selected = [] }
                        }
                        if selecting { selectionActions }
                        if visibleCards.isEmpty {
                            PaperPanel { Text("まだカードがありません。Discoverで保存するか、追加から言葉を作ってみよう。") }
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 16)], spacing: 16) {
                                ForEach(visibleCards) { entry in cardTile(entry) }
                            }
                        }
                        PrimaryButton("この\(currentFolder == nil ? "コレクション" : "フォルダ")で遊ぶ", icon: "play.fill") {
                            play(currentFolder.map { folder in allCards.filter { folder.cardIDs.contains($0.id) } } ?? allCards)
                        }.disabled(currentFolder == nil ? allCards.isEmpty : !allCards.contains { currentFolder!.cardIDs.contains($0.id) })
                        if currentFolder != nil {
                            Button("コレクションからカードを追加", systemImage: "plus") { addingCards = true }
                                .frame(minHeight: 44)
                        }
                    }.padding(20).frame(maxWidth: SnaptaSpacing.maxContentWidth).frame(maxWidth: .infinity)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if folderID != nil { Button("戻る", systemImage: "chevron.left") { folderID = nil; search = ""; selected = []; selecting = false } }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("単語帳", systemImage: "book.closed") { showNotebook = true } }
            }
            .sheet(isPresented: $showNotebook) {
                NavigationStack { JapaneseBackground { NotebookScreen(flow: flow) }
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("閉じる") { showNotebook = false } } } }
            }
            .sheet(item: $detail) { entry in
                if flow.entries.contains(where: { $0.id == entry.id }) {
                    WordDetailScreen(flow: flow, entryID: entry.id, close: { detail = nil })
                } else {
                    NavigationStack {
                        JapaneseBackground { ScrollView { PaperPanel { WordMeaningContent(entry: entry) }.padding(20) } }
                            .navigationTitle("ことばの詳細").navigationBarTitleDisplayMode(.inline)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("閉じる") { detail = nil } } }
                    }
                }
            }
            .sheet(isPresented: $addingCards) { addCardsSheet }
            .fullScreenCover(isPresented: $showGame) {
                JapaneseBackground {
                    VStack {
                        HStack { Spacer(); Button("閉じる", systemImage: "xmark") { showGame = false } }.padding()
                        QuizScreen(flow: flow, entries: gameCards, onFinish: { showGame = false })
                    }
                }
            }
            .alert(renaming == nil ? "フォルダを作成" : "名前を変更", isPresented: $naming) {
                TextField("名前", text: $name)
                Button("保存") {
                    if let renaming { store.rename(renaming, name: name) } else { store.createFolder(name) }
                }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("キャンセル", role: .cancel) {}
            }
            .confirmationDialog(moving ? "移動先" : "追加先", isPresented: $destination, titleVisibility: .visible) {
                ForEach(store.folders) { folder in
                    Button(folder.name) {
                        store.add(selected, to: folder.id, movingFrom: moving ? folderID : nil)
                        selected = []; selecting = false
                    }
                }
            }
        }.tint(SnaptaTheme.indigo)
    }

    private var foldersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("フォルダ").font(.headline)
                Spacer()
                Button("作成", systemImage: "folder.badge.plus") { renaming = nil; name = ""; naming = true }
            }
            ForEach(Array(store.folders.enumerated()), id: \.element.id) { index, folder in
                HStack(spacing: 12) {
                    Button {
                        if folderSelection.contains(folder.id) { folderSelection.remove(folder.id) } else { folderSelection.insert(folder.id) }
                    } label: { Image(systemName: folderSelection.contains(folder.id) ? "checkmark.circle.fill" : "circle").frame(width: 32, height: 44) }
                        .accessibilityLabel("\(folder.name)を混合かるたに\(folderSelection.contains(folder.id) ? "含めない" : "含める")")
                    Button { folderID = folder.id; selected = []; search = "" } label: {
                        HStack {
                            if let cover = cover(for: folder) {
                                KarutaCardView(entry: cover, border: SnaptaTheme.moss).frame(width: 40, height: 54).accessibilityHidden(true)
                            } else { Image(systemName: "folder").frame(width: 40, height: 54) }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(folder.name).fontWeight(.semibold)
                                Text("\(allCards.filter { folder.cardIDs.contains($0.id) }.count)枚 · 非公開").font(.caption).foregroundStyle(SnaptaTheme.ink.opacity(0.55))
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }.frame(minHeight: 60)
                    }.buttonStyle(.plain)
                }
                .contextMenu {
                    Button("名前を変更", systemImage: "pencil") { renaming = folder.id; name = folder.name; naming = true }
                    if index > 1 { Button("上へ", systemImage: "arrow.up") { store.reorder(from: IndexSet(integer: index), to: index - 1) } }
                    if index > 0 && index < store.folders.count - 1 { Button("下へ", systemImage: "arrow.down") { store.reorder(from: IndexSet(integer: index), to: index + 2) } }
                    if index > 0 { Button("フォルダを削除（カードは残す）", systemImage: "trash", role: .destructive) { store.deleteFolder(folder.id); folderSelection.remove(folder.id) } }
                }
                Divider()
            }
            if !folderSelection.isEmpty {
                Button("選んだ\(folderSelection.count)フォルダで混合かるた", systemImage: "play.fill") {
                    let ids = store.folders.filter { folderSelection.contains($0.id) }.reduce(into: Set<UUID>()) { $0.formUnion($1.cardIDs) }
                    play(allCards.filter { ids.contains($0.id) })
                }.frame(minHeight: 44)
                    .disabled(!store.folders.contains { folderSelection.contains($0.id) && !Set(allCards.map(\.id)).isDisjoint(with: $0.cardIDs) })
            }
        }
    }
    private var selectionActions: some View {
        HStack {
            Text("\(selected.count)枚").font(.caption)
            Button("追加") { moving = false; destination = true }.disabled(selected.isEmpty)
            if let folderID {
                Button("移動") { moving = true; destination = true }.disabled(selected.isEmpty)
                Button("外す", role: .destructive) { store.remove(selected, from: folderID); selected = [] }.disabled(selected.isEmpty)
            } else {
                Button("削除", role: .destructive) { delete(selected); selected = [] }.disabled(selected.isEmpty)
            }
        }.frame(minHeight: 44)
    }
    private func cardTile(_ entry: KarutaEntry) -> some View {
        Button {
            if selecting {
                if selected.contains(entry.id) { selected.remove(entry.id) } else { selected.insert(entry.id) }
            } else { detail = entry }
        } label: {
            KarutaCardView(entry: entry, border: SnaptaTheme.indigo).frame(height: 200)
                .overlay(alignment: .topTrailing) {
                    if selecting { Image(systemName: selected.contains(entry.id) ? "checkmark.circle.fill" : "circle").padding(8).background(SnaptaTheme.paperLight, in: Circle()) }
                }
        }.buttonStyle(.plain)
            .accessibilityLabel("\(entry.word)\(selected.contains(entry.id) ? "、選択中" : "")")
            .contextMenu {
                Button("フォルダに追加", systemImage: "folder.badge.plus") { selected = [entry.id]; moving = false; destination = true }
                if let folderID {
                    Button("別フォルダへ移動", systemImage: "folder") { selected = [entry.id]; moving = true; destination = true }
                    Button("カバーに設定", systemImage: "photo") { store.setCover(entry.id, folderID: folderID) }
                    Button("このフォルダから外す", systemImage: "minus.circle", role: .destructive) { store.remove([entry.id], from: folderID) }
                } else {
                    Button("コレクションから削除", systemImage: "trash", role: .destructive) { delete([entry.id]) }
                }
            }
    }
    private func cover(for folder: CardFolder) -> KarutaEntry? {
        allCards.first { $0.id == folder.coverID } ?? allCards.first { folder.cardIDs.contains($0.id) }
    }
    private var addCardsSheet: some View {
        NavigationStack {
            List(allCards) { entry in
                Button {
                    guard let folderID else { return }
                    store.add([entry.id], to: folderID)
                } label: {
                    HStack {
                        Text(entry.word); Spacer()
                        if currentFolder?.cardIDs.contains(entry.id) == true { Image(systemName: "checkmark") }
                    }
                }
            }.navigationTitle("カードを追加")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完了") { addingCards = false } } }
        }.tint(SnaptaTheme.indigo)
    }
    private func delete(_ ids: Set<UUID>) {
        guard store.deleteCollected(ids) else { return }
        for id in ids where flow.entries.contains(where: { $0.id == id }) { flow.deleteRecord(id: id) }
    }
    private func play(_ cards: [KarutaEntry]) {
        guard !cards.isEmpty else { return }
        gameCards = cards; showGame = true
    }
}
