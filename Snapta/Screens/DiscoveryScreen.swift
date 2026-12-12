import SwiftUI

struct DiscoveryScreen: View {
    @ObservedObject var store: CollectionStore
    @StateObject private var service = DiscoveryService()
    @Environment(\.openSpeechSettings) private var openSpeechSettings
    @Environment(\.openControlsHelp) private var openControlsHelp
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mode = "For You"
    @State private var category = "すべて"
    @State private var language = "すべて"
    @State private var search = ""
    @State private var detail: PublicCard?
    @State private var showsSearch = false
    @State private var remix: KarutaEntry?
    @State private var pendingRemix: KarutaEntry?
    @State private var feedback: String?
    @GestureState private var drag = CGSize.zero

    private var feed: [PublicCard] {
        store.ranked(service.cards, mode: mode).filter {
            (category == "すべて" || $0.entry.categoryText == category) &&
            (language == "すべて" || $0.language == language) &&
            (search.isEmpty || "\($0.entry.word) \($0.entry.reading) \($0.entry.meaningText)".localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    ScreenHeader(title: "探す")
                    Button { showsSearch.toggle() } label: { Image(systemName: "magnifyingglass").dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(width: 44, height: 44) }.accessibilityLabel("検索")
                    Menu {
                        Picker("カテゴリー", selection: $category) {
                            ForEach(["すべて"] + Array(Set(service.cards.map { $0.entry.categoryText })).sorted(), id: \.self) { Text($0).tag($0) }
                        }
                        Picker("言語", selection: $language) {
                            ForEach(["すべて"] + Array(Set(service.cards.map(\.language))).sorted(), id: \.self) { Text(UICopy.language($0)).tag($0) }
                        }
                        if let message = service.message {
                            Section { Text(message); Button("再試行") { Task { await service.load() } } }
                        }
                        Button("音声", systemImage: "speaker.wave.2") { openSpeechSettings(feed.first?.entry) }
                        Button("操作ガイド", systemImage: "questionmark.circle", action: openControlsHelp)
                    } label: { Image(systemName: "line.3.horizontal.decrease").dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(width: 44, height: 44) }.accessibilityLabel("カテゴリーと言語で絞り込む")
                }
                if showsSearch { TextField("単語を検索", text: $search).textFieldStyle(.roundedBorder).frame(minHeight: 44) }
                Picker("フィード", selection: $mode) {
                    ForEach(["For You", "Trending", "New"], id: \.self) { Text(UICopy.feed($0)).tag($0) }
                }.pickerStyle(.segmented).frame(minHeight: 44)
                if service.loading { ProgressView().padding() }
                if let message = service.message, message.contains("読み込め") {
                    Text("通信エラー").font(.caption).foregroundStyle(SnaptaTheme.ink.opacity(0.6))
                }
                if let card = feed.first {
                    VStack(spacing: 12) {
                        KarutaCardView(entry: card.entry, border: SnaptaTheme.indigo)
                            .frame(width: 260, height: 350)
                            .offset(x: reduceMotion ? 0 : drag.width)
                            .rotationEffect(.degrees(reduceMotion ? 0 : Double(drag.width / 24)))
                            .onTapGesture { store.view(card); detail = card }

                            .simultaneousGesture(DragGesture(minimumDistance: 20)
                                .updating($drag) { value, state, _ in
                                    if abs(value.translation.width) > abs(value.translation.height) { state = value.translation }
                                }
                                .onEnded { value in
                                    guard abs(value.translation.width) > 80,
                                          abs(value.translation.width) > abs(value.translation.height) else { return }
                                    swipe(card, save: value.translation.width > 0)
                                })
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(card.entry.word)、\(card.entry.reading)、\(card.entry.meaningText)、\(card.creator)")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { store.view(card); detail = card }
                            .accessibilityHint("タップで詳細。下のボタンで保存・スキップできます")
                            .accessibilityAction(named: "保存") { swipe(card, save: true) }
                            .accessibilityAction(named: "スキップ") { swipe(card, save: false) }
                        Text(card.entry.meaningText).font(.body).lineLimit(2).multilineTextAlignment(.center)
                        if card.entry.dictionaryEntry?.meaningIsVerified == false { Text("意味・出典は未確認").font(.caption).foregroundStyle(SnaptaTheme.vermilion) }
                        HStack(spacing: 12) {
                            IconAction("元に戻す", systemImage: "arrow.uturn.backward") { if store.undoSwipe() != nil { feedback = "戻しました" } }.disabled(store.undo == nil)
                            IconAction("スキップ", systemImage: "xmark") { swipe(card, save: false) }
                            IconAction("保存", systemImage: "bookmark.fill") { swipe(card, save: true) }
                        }.buttonStyle(.bordered).controlSize(.large)
                    }.padding(.vertical, 8)
                    destinationMenu
                } else if !service.loading {
                    PaperPanel {
                        VStack(spacing: 12) {
                            Image(systemName: "sparkle.magnifyingglass").font(.largeTitle)
                            Text(search.isEmpty && category == "すべて" && language == "すべて" ? "すべて見ました" : "見つかりません")
                                .multilineTextAlignment(.center)
                            IconAction("元に戻す", systemImage: "arrow.uturn.backward") { _ = store.undoSwipe() }.disabled(store.undo == nil).frame(minHeight: 44)
                            Button("リセット") { search = ""; category = "すべて"; language = "すべて" }.frame(minHeight: 44)
                        }
                    }
                }
                if let feedback { Text(feedback).font(.subheadline).foregroundStyle(SnaptaTheme.moss).accessibilityAddTraits(.updatesFrequently) }
            }.padding(20).frame(maxWidth: SnaptaSpacing.maxContentWidth)
                .frame(maxWidth: .infinity)
        }
        .task { await service.load() }
        .task(id: feedback) {
            guard feedback != nil else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            feedback = nil
        }
        .sheet(item: $remix) { entry in
            GeneratedCardEditor(entry: entry) { edited in
                if let existing = store.savedEntries.first(where: { $0.collectionIdentity == edited.collectionIdentity }) {
                    var replacement = edited; replacement.id = existing.id
                    return store.updateSavedEntry(replacement)
                }
                let card = PublicCard(entry: edited, creator: "あなた", language: edited.dictionaryEntry?.language ?? "ja", createdAt: .now, saves: 0, allowsRemix: false)
                return store.saveBatch([card], folderID: store.destination.id, folderName: "Saved") != nil
            }
        }
        .sheet(item: $detail, onDismiss: { if let pendingRemix { remix = pendingRemix; self.pendingRemix = nil } }) { card in
            NavigationStack {
                JapaneseBackground {
                    ScrollView {
                        PaperPanel {
                            VStack(spacing: 16) {
                                WordMeaningContent(entry: card.entry)
                                Text(originTitle(card)).font(.caption)
                                if card.allowsRemix {
                                    Button("写真を変える", systemImage: "camera") {
                                        var copy = card.entry; copy.id = UUID(); copy.imageData = nil; copy.publicationConsentAt = nil; copy.contentReviewedAt = nil
                                        copy.isUserCreated = true
                                        copy.creationMethod = card.entry.creationMethod == .aiGenerated ? .aiGenerated : .userCreated
                                        copy.remixSourceCardID = card.id; copy.remixCreator = card.creator; copy.remixPermissionGranted = true
                                        pendingRemix = copy; detail = nil
                                    }.frame(minHeight: 44)
                                }
                                Text("\(UICopy.language(card.language)) · \(card.creator)").font(.caption)
                            }
                        }.padding(20)
                    }
                }.navigationTitle("詳細").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { IconAction("閉じる", systemImage: "xmark") { detail = nil } } }
            }.tint(SnaptaTheme.indigo)
        }
    }
    private func originTitle(_ card: PublicCard) -> String {
        if OfficialStarterDeck.cards.contains(where: { $0.id == card.id }) { return "公式" }
        return card.entry.creationMethod == nil ? "ユーザー作成" : card.entry.originTitle
    }
    private var destinationMenu: some View {
        Menu {
            ForEach(store.folders) { folder in Button(UICopy.folder(folder.name)) { store.chooseDestination(folder.id) } }
        } label: {
            Label(UICopy.folder(store.destination.name), systemImage: "folder").font(.subheadline)
                .frame(minHeight: 44)
            Image(systemName: "chevron.down").font(.caption)
        }.accessibilityLabel("保存先、\(UICopy.folder(store.destination.name))")
    }
    private func swipe(_ card: PublicCard, save: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            if store.swipe(card, save: save) {
                feedback = save ? "保存しました" : "スキップ"
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }
}
