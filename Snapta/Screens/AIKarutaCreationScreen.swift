import SwiftUI

struct AddEntryScreen: View {
    @ObservedObject var flow: LearningFlow
    @ObservedObject var store: CollectionStore
    let close: () -> Void
    let didAdd: () -> Void
    @State private var route: String?
    var body: some View {
        Group {
            if route == "manual" { AddWordFlowScreen(flow: flow, cancel: { route = nil }, didAdd: didAdd) }
            else if route == "ai" { AIKarutaCreationScreen(flow: flow, store: store, close: close) }
            else {
                NavigationStack {
                    JapaneseBackground {
                        VStack(spacing: 20) {
                            ScreenHeader(title: "つくる")
                            PaperPanel { PrimaryButton("自分で", icon: "camera") { route = "manual" }.accessibilityLabel("自分でつくる") }
                            PaperPanel { PrimaryButton("AIで", icon: "sparkles") { route = "ai" }.accessibilityLabel("AIでつくる") }
                            Spacer()
                        }.padding(20).frame(maxWidth: SnaptaSpacing.maxContentWidth).frame(maxWidth: .infinity)
                    }.toolbar { ToolbarItem(placement: .cancellationAction) { IconAction("閉じる", systemImage: "xmark", action: close) } }
                }
            }
        }.tint(SnaptaTheme.indigo)
    }
}

struct AIKarutaCreationScreen: View {
    enum Method: String, CaseIterable { case theme = "テーマから作る", photo = "写真から作る", collection = "コレクションから作る" }
    struct Draft: Identifiable {
        var id: UUID { entry.id }
        var entry: KarutaEntry
        var candidate: GenerationCandidate
        var accepted: Bool?
        var images: [GenerationImageCandidate] = []
    }
    @ObservedObject var flow: LearningFlow
    @ObservedObject var store: CollectionStore
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var method: Method
    @State private var theme = ""
    @State private var language = "ja"
    @State private var difficulty = 0
    @State private var includeUnreviewed = false
    @State private var count = 10
    @State private var selectedFolderID: UUID?
    @State private var photo: UIImage?
    @State private var pickerSource: PickerSource?
    @State private var generating = false
    @State private var generationTask: Task<Void, Never>?
    @State private var generationID = UUID()
    @State private var result: GenerationResult?
    @State private var drafts: [Draft] = []
    @State private var history: [UUID] = []
    @State private var editing: KarutaEntry?
    @State private var error: String?
    @State private var saveFolderID: UUID?
    @State private var folderName = "新しいかるた"
    @State private var savedFolderID: UUID?
    @State private var savedMessage: String?
    @State private var showsGame = false
    @StateObject private var publicImages = DiscoveryService()
    @GestureState private var drag: CGSize = .zero

    init(flow: LearningFlow, store: CollectionStore, folderID: UUID? = nil, close: @escaping () -> Void) {
        self.flow = flow; self.store = store; self.close = close
        _method = State(initialValue: folderID == nil ? .theme : .collection)
        _selectedFolderID = State(initialValue: folderID)
        _saveFolderID = State(initialValue: folderID)
    }
    private var allCollected: [KarutaEntry] {
        var ids = Set<UUID>()
        return (store.savedEntries + flow.entries.filter { $0.isUserCreated || $0.isLearned }).filter { ids.insert($0.id).inserted }
    }
    private var contextCards: [KarutaEntry] {
        guard let selectedFolderID else { return allCollected }
        let ids = store.folders.first { $0.id == selectedFolderID }?.cardIDs ?? []
        return allCollected.filter { ids.contains($0.id) }
    }
    private var current: Draft? { drafts.first { $0.accepted == nil } }
    private var accepted: [KarutaEntry] { drafts.filter { $0.accepted == true }.map(\.entry) }
    private var playable: [KarutaEntry] { accepted.filter(\.isLearned) }
    private var canGenerate: Bool {
        switch method {
        case .theme: !theme.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .photo: photo != nil
        case .collection: !contextCards.isEmpty
        }
    }
    var body: some View {
        NavigationStack {
            JapaneseBackground {
                ScrollView {
                    VStack(spacing: 20) {
                        ScreenHeader(title: "AIでつくる")
                        if result == nil { input }
                        else { review }
                        if let error { Text(error).font(.subheadline).foregroundStyle(SnaptaTheme.vermilion).accessibilityAddTraits(.updatesFrequently) }
                    }.padding(20).frame(maxWidth: SnaptaSpacing.maxContentWidth).frame(maxWidth: .infinity)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { IconAction("閉じる", systemImage: "xmark") { cancelGeneration(); close() } }
                if result != nil { ToolbarItem(placement: .confirmationAction) { Button("やり直す") { cancelGeneration(); result = nil; drafts = []; history = []; savedMessage = nil; savedFolderID = nil } } }
            }
            .sheet(item: $pickerSource) { source in
                ImagePicker(sourceType: source.uiSource, image: $photo) { _ in pickerSource = nil }
            }
            .sheet(item: $editing) { entry in
                GeneratedCardEditor(entry: entry, imageCandidates: drafts.first { $0.id == entry.id }?.images ?? []) { edited in
                    guard let index = drafts.firstIndex(where: { $0.id == edited.id }) else { return false }
                    drafts[index].entry = edited; savedMessage = nil; return true
                }
            }
            .fullScreenCover(isPresented: $showsGame) {
                JapaneseBackground {
                    VStack {
                        HStack { Spacer(); IconAction("閉じる", systemImage: "xmark") { showsGame = false }.frame(minHeight: 44) }.padding(.horizontal, 20)
                        QuizScreen(flow: flow, entries: playable, collection: store, onFinish: { showsGame = false })
                    }
                }
            }
            .onDisappear { cancelGeneration() }
        }.tint(SnaptaTheme.indigo)
    }
    private var input: some View {
        VStack(spacing: 20) {
            Picker("つくり方", selection: $method) {
                Text("テーマ").tag(Method.theme)
                Label("写真", systemImage: "photo").labelStyle(.iconOnly).tag(Method.photo)
                Label("フォルダ", systemImage: "folder").labelStyle(.iconOnly).tag(Method.collection)
            }.pickerStyle(.segmented).frame(minHeight: 44)
            PaperPanel {
                VStack(spacing: 16) {
                    switch method {
                    case .theme:
                        TextField("例：宇宙の不思議", text: $theme, axis: .vertical).textFieldStyle(.roundedBorder).frame(minHeight: 44).accessibilityLabel("テーマ")
                    case .photo:
                        if let photo { Image(uiImage: photo).resizable().scaledToFit().frame(maxHeight: 180) }
                        Menu {
                            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("撮る", systemImage: "camera") { pickerSource = .camera } }
                            Button("写真", systemImage: "photo") { pickerSource = .library }
                        } label: { Label(photo == nil ? "写真" : "変更", systemImage: "photo").frame(minHeight: 44) }
                        Text("写真は自動公開されません").font(.caption)
                    case .collection:
                        Picker("フォルダ", selection: $selectedFolderID) {
                            Text("すべて").tag(nil as UUID?)
                            ForEach(store.folders) { folder in Text(UICopy.folder(folder.name)).tag(Optional(folder.id)) }
                        }.frame(minHeight: 44)
                        Text("\(contextCards.count)枚").font(.caption)
                    }
                    DisclosureGroup("設定") {
                        VStack {
                            Toggle("未確認のことばも探す", isOn: $includeUnreviewed).frame(minHeight: 44)
                            if includeUnreviewed { Text("意味や読みが違うことがあります。大人と確認して使おう。").font(.body).foregroundStyle(SnaptaTheme.vermilion) }
                            Picker("言語", selection: $language) { Text("日本語").tag("ja"); Text("英語").tag("en") }.frame(minHeight: 44)
                            Picker("難易度", selection: $difficulty) {
                                Text("すべて").tag(0); Text("初級").tag(1); Text("中級").tag(2); Text("上級").tag(3)
                            }.frame(minHeight: 44)
                            if difficulty != 0 { Text("未設定の語は対象外").font(.caption) }
                            Picker("枚数", selection: $count) { ForEach([5, 10, 20, 30], id: \.self) { Text("\($0)枚").tag($0) } }.frame(minHeight: 44)
                        }.padding(.top, 12)
                    }.frame(minHeight: 44)
                }
            }
            if generating {
                ProgressView("作成中…")
                Button("中止") { cancelGeneration() }.frame(minHeight: 44)
            } else { PrimaryButton("つくる", icon: "sparkles", action: generate).disabled(!canGenerate) }
            if includeUnreviewed { Text("意味・出典は未確認").font(.caption).foregroundStyle(SnaptaTheme.ink.opacity(0.6)) }
        }
    }
    private var review: some View {
        VStack(spacing: 16) {
            if let result {
                HStack { Text("\(drafts.count)枚 / \(result.requested)枚"); Spacer(); Label("\(accepted.count)枚", systemImage: "checkmark") }.font(.subheadline)
                if !drafts.isEmpty { Text("意味・出典は未確認").font(.caption).foregroundStyle(SnaptaTheme.vermilion) }
                if drafts.isEmpty {
                    PaperPanel { Text(includeUnreviewed ? "見つかりません。テーマを変えてみよう。" : "確認済みのことばが見つかりませんでした。") }
                }
                if let current {
                    DiscoveryWordCard(entry: current.entry).frame(width: 250, height: 340)
                        .offset(x: reduceMotion ? 0 : drag.width).rotationEffect(.degrees(reduceMotion ? 0 : drag.width / 24))
                        .onTapGesture { editing = current.entry }
                        .simultaneousGesture(DragGesture(minimumDistance: 20).updating($drag) { value, state, _ in
                            if abs(value.translation.width) > abs(value.translation.height) { state = value.translation }
                        }.onEnded { value in
                            if abs(value.translation.width) > 80 && abs(value.translation.width) > abs(value.translation.height) { decide(current.id, accepted: value.translation.width > 0) }
                        })
                        .accessibilityAction { editing = current.entry }
                        .accessibilityAction(named: "採用") { decide(current.id, accepted: true) }
                        .accessibilityAction(named: "除外") { decide(current.id, accepted: false) }
                    HStack {
                        IconAction("元に戻す", systemImage: "arrow.uturn.backward", action: undo).disabled(history.isEmpty)
                        IconAction("除外", systemImage: "xmark") { decide(current.id, accepted: false) }
                        IconAction("採用", systemImage: "checkmark") { decide(current.id, accepted: true) }
                    }.buttonStyle(.bordered).controlSize(.large)
                } else if !drafts.isEmpty {
                    Text("確認完了").font(.headline)
                    IconAction("元に戻す", systemImage: "arrow.uturn.backward", action: undo).frame(minHeight: 44).disabled(history.isEmpty)
                }
                if !accepted.isEmpty {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(accepted) { entry in
                                Button { editing = entry } label: { DiscoveryWordCard(entry: entry).frame(width: 110, height: 155) }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                DisclosureGroup("情報") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("辞書から関連することばを選びました。")
                        if let count = result.dictionaryCount { Text("検索対象: \(count.formatted())語") }
                        if let current, let predicted = current.candidate.categoryPrediction {
                            Text("分類（参考）: \(predicted)、スコア \((current.candidate.categoryScore ?? 0).formatted(.number.precision(.fractionLength(3))))")
                        }
                        ForEach(result.notices, id: \.self) { Text($0) }
                        if !result.photoClues.isEmpty { DisclosureGroup("写真の手がかり") { Text(result.photoClues.joined(separator: "、")) }.frame(minHeight: 44) }
                        Text("自動照合がなくても、写真を確認して使えます。")
                        Button("画像を探す（通信）") {
                            Task { await publicImages.load(); addPublicImageCandidates() }
                        }.frame(minHeight: 44)
                        if publicImages.loading { ProgressView() }
                        if let message = publicImages.message { Text(message) }
                    }.font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(minHeight: 44)
                if !drafts.isEmpty {
                    Menu {
                        Button("新しく") { saveFolderID = nil }
                        ForEach(store.folders) { folder in Button(UICopy.folder(folder.name)) { saveFolderID = folder.id } }
                    } label: { Label(store.folders.first { $0.id == saveFolderID }.map { UICopy.folder($0.name) } ?? "新しく", systemImage: "folder").frame(minHeight: 44) }
                    if saveFolderID == nil { TextField("名前", text: $folderName).textFieldStyle(.roundedBorder).frame(minHeight: 44) }
                    PrimaryButton("保存", icon: "folder.badge.plus", action: save).disabled(accepted.isEmpty || (saveFolderID == nil && folderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                    if !playable.isEmpty {
                        PrimaryButton("あそぶ", icon: "play.fill") { showsGame = true }.disabled(playable.count < KarutaGameViewModel.minimumCardCount)
                    }
                    if playable.count < KarutaGameViewModel.minimumCardCount { Text("写真が2枚必要です").font(.caption) }
                    if let savedMessage { Text(savedMessage).foregroundStyle(SnaptaTheme.moss).accessibilityAddTraits(.updatesFrequently) }
                }
            }
        }
    }
    private func generate() {
        cancelGeneration(); error = nil; generating = true; let id = UUID(); generationID = id
        let context = method == .collection ? contextCards.map { $0.word + " " + $0.meaningText + " " + $0.categoryText } : []
        let request = GenerationRequest(theme: method == .theme ? theme : "", language: language, difficulty: difficulty == 0 ? nil : difficulty,
                                        count: count, includeUnreviewed: includeUnreviewed, photograph: nil,
                                        context: context, excludedWords: Set(allCollected.map(\.collectionIdentity)), excludedDictionaryIDs: Set(allCollected.compactMap { $0.dictionaryEntry?.id }), categoryInterests: store.interestProfile)
        let local = localImages()
        let selectedPhoto = method == .photo ? photo : nil
        generationTask = Task {
            do {
                var request = request
                let inputPhoto: Data?
                if let selectedPhoto { inputPhoto = await PhotoPreparation.shared.jpegData(selectedPhoto) } else { inputPhoto = nil }
                try Task.checkCancellation()
                request.photograph = inputPhoto
                if selectedPhoto != nil && inputPhoto == nil { throw GenerationError.noPhotoClues }
                let output = try await KarutaGenerationService.shared.generate(request)
                var next: [Draft] = []
                for candidate in output.candidates {
                    try Task.checkCancellation()
                    let word = candidate.word
                    var entry = KarutaEntry(word: word.word, reading: word.reading ?? "", imageTitle: "探してみよう", symbol: "camera", isUserCreated: true,
                                            meaning: word.definition, category: word.category, dictionaryEntry: word, creationMethod: .aiGenerated)
                    entry.generationTheme = method == .theme ? theme : method.rawValue
                    entry.generationRetrievalMethod = output.retrievalMethod
                    var images = local.filter { image in
                        let tokens = KarutaGenerationService.tokens(word.searchText + " " + word.visualText, language: word.language ?? "ja")
                        return !tokens.isDisjoint(with: KarutaGenerationService.tokens(image.title, language: word.language ?? "ja"))
                    }
                    if let inputPhoto { images.insert(.init(id: UUID(), image: inputPhoto, title: "選んだ写真"), at: 0) }
                    images = Array(images.prefix(4))
                    for image in images {
                        if let assessment = try? await KarutaGenerationService.shared.assessPhoto(image.image, for: word), assessment.tier == .automatic {
                            entry.imageData = image.image; entry.imageAssessment = assessment.record; entry.imageAssessment?.sourceCardID = image.sourceCardID
                            entry.imageTitle = image.title; break
                        }
                    }
                    next.append(Draft(entry: entry, candidate: candidate, images: images))
                }
                guard !Task.isCancelled, generationID == id else { return }
                drafts = next; result = output; history = []; savedFolderID = nil
                folderName = method == .theme ? String(theme.prefix(40)) + "のかるた" : "発見のかるた"
                generating = false
            } catch {
                guard !Task.isCancelled, generationID == id else { return }
                self.error = "うまく探せませんでした。テーマや写真を変えてみよう。"; generating = false
            }
        }
    }
    private func localImages() -> [GenerationImageCandidate] {
        var images = flow.entries.filter { $0.imageData != nil }.map { GenerationImageCandidate(id: $0.id, image: $0.imageData!, title: $0.word + " " + $0.meaningText, sourceCardID: $0.id) }
        images += (store.state.saved.filter(\.allowsRemix) + OfficialStarterDeck.cards).compactMap { card in
            card.entry.imageData.map { GenerationImageCandidate(id: card.id, image: $0, title: card.entry.word + " " + card.entry.meaningText, sourceCardID: card.id) }
        }
        var seen = Set<UUID>(); return images.filter { seen.insert($0.id).inserted }
    }
    private func addPublicImageCandidates() {
        for index in drafts.indices {
            let word = drafts[index].candidate.word
            let expected = KarutaGenerationService.tokens(word.searchText + " " + word.visualText, language: word.language ?? "ja")
            let images = publicImages.cards.filter { card in
                card.allowsRemix && card.entry.imageData != nil && !expected.isDisjoint(with: KarutaGenerationService.tokens(card.entry.word + " " + card.entry.meaningText, language: word.language ?? "ja"))
            }.prefix(4).map { card in
                GenerationImageCandidate(id: card.id, image: card.entry.imageData!, title: card.entry.word + " · " + card.creator, sourceCardID: card.id)
            }
            var ids = Set(drafts[index].images.map(\.id))
            drafts[index].images += images.filter { ids.insert($0.id).inserted }
        }
    }
    private func cancelGeneration() { generationID = UUID(); generationTask?.cancel(); generationTask = nil; generating = false }
    private func decide(_ id: UUID, accepted: Bool) {
        guard let index = drafts.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { drafts[index].accepted = accepted; if accepted { drafts[index].entry.contentReviewedAt = .now }; history.append(id) }
        UIImpactFeedbackGenerator(style: .light).impactOccurred(); savedMessage = nil
    }
    private func undo() {
        guard let id = history.popLast(), let index = drafts.firstIndex(where: { $0.id == id }) else { return }
        drafts[index].accepted = nil; savedMessage = nil
    }
    private func save() {
        let cards = accepted.map { PublicCard(entry: $0, creator: "あなた", language: $0.dictionaryEntry?.language ?? language, createdAt: .now, saves: 0, allowsRemix: false) }
        guard let id = store.saveBatch(cards, folderID: savedFolderID ?? saveFolderID, folderName: folderName) else { error = store.error ?? "保存できませんでした。"; return }
        savedFolderID = id; savedMessage = "\(accepted.count)枚保存しました"
    }
}

#if DEBUG
extension AIKarutaCreationScreen {
    static func copyReview(flow: LearningFlow, store: CollectionStore, kind: String, word: DictionaryWord, entry: KarutaEntry) -> Self {
        var view = Self(flow: flow, store: store, close: {})
        view._method = State(initialValue: kind == "ai-photo" ? .photo : kind == "ai-folder" ? .collection : .theme)
        if ["ai-review", "ai-end", "ai-empty"].contains(kind) {
            let candidate = GenerationCandidate(word: word, relevance: 1, reason: "テーマと一致")
            view._result = State(initialValue: GenerationResult(candidates: kind == "ai-empty" ? [] : [candidate], requested: 10, retrievalMethod: "lexical", photoClues: [], notices: ["意味・出典は未確認です。"], dictionaryCount: 30012))
            view._drafts = State(initialValue: kind == "ai-empty" ? [] : [Draft(entry: entry, candidate: candidate, accepted: kind == "ai-end" ? true : nil)])
        }
        return view
    }
}
#endif
