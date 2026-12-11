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
                            ScreenHeader(title: "カードを作る")
                            PaperPanel { PrimaryButton("自分で作る", icon: "camera") { route = "manual" } }
                            PaperPanel { PrimaryButton("AIで作る", icon: "sparkles") { route = "ai" } }
                            Spacer()
                        }.padding(20).frame(maxWidth: SnaptaSpacing.maxContentWidth).frame(maxWidth: .infinity)
                    }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる", action: close) } }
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
                        ScreenHeader(title: "AIでかるたを作る")
                        if result == nil { input }
                        else { review }
                        if let error { Text(error).font(.subheadline).foregroundStyle(SnaptaTheme.vermilion).accessibilityAddTraits(.updatesFrequently) }
                    }.padding(20).frame(maxWidth: SnaptaSpacing.maxContentWidth).frame(maxWidth: .infinity)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("閉じる") { cancelGeneration(); close() } }
                if result != nil { ToolbarItem(placement: .confirmationAction) { Button("作り直す") { cancelGeneration(); result = nil; drafts = []; history = []; savedMessage = nil; savedFolderID = nil } } }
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
                        HStack { Spacer(); Button("閉じる", systemImage: "xmark") { showsGame = false }.frame(minHeight: 44) }.padding(.horizontal, 20)
                        QuizScreen(flow: flow, entries: playable, collection: store, onFinish: { showsGame = false })
                    }
                }
            }
            .onDisappear { cancelGeneration() }
        }.tint(SnaptaTheme.indigo)
    }
    private var input: some View {
        VStack(spacing: 20) {
            ForEach(Method.allCases, id: \.self) { option in
                Button { method = option } label: {
                    HStack {
                        Image(systemName: option == .theme ? "sparkles" : option == .photo ? "camera" : "folder")
                        Text(option.rawValue); Spacer(); if method == option { Image(systemName: "checkmark") }
                    }.frame(minHeight: 44).padding(.horizontal, 16).background(SnaptaTheme.paperLight).foregroundStyle(SnaptaTheme.indigo)
                }.buttonStyle(.plain).accessibilityAddTraits(method == option ? .isSelected : [])
            }
            PaperPanel {
                VStack(spacing: 16) {
                    switch method {
                    case .theme:
                        TextField("例：珍しい植物、日本の伝統文化", text: $theme, axis: .vertical).textFieldStyle(.roundedBorder).frame(minHeight: 44).accessibilityLabel("テーマ")
                    case .photo:
                        if let photo { Image(uiImage: photo).resizable().scaledToFit().frame(maxHeight: 180) }
                        Menu {
                            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("カメラで撮る", systemImage: "camera") { pickerSource = .camera } }
                            Button("写真を選ぶ", systemImage: "photo") { pickerSource = .library }
                        } label: { Label(photo == nil ? "写真を選ぶ" : "写真を変更", systemImage: "photo").frame(minHeight: 44) }
                        Text("写真は端末内で解析します。").font(.caption)
                    case .collection:
                        Picker("フォルダ", selection: $selectedFolderID) {
                            Text("すべてのカード").tag(nil as UUID?)
                            ForEach(store.folders) { folder in Text(folder.name).tag(Optional(folder.id)) }
                        }.frame(minHeight: 44)
                        Text("\(contextCards.count)枚を手がかりに、未保存のことばを探します。").font(.caption)
                    }
                    DisclosureGroup("お好みで設定") {
                        VStack {
                            Picker("言語", selection: $language) { Text("日本語").tag("ja"); Text("English").tag("en") }
                            Picker("難易度", selection: $difficulty) {
                                Text("すべて").tag(0); Text("初級").tag(1); Text("中級").tag(2); Text("上級").tag(3)
                            }
                            if difficulty != 0 { Text("難易度が未設定の語は、絞り込みから除外します。").font(.caption) }
                            Picker("カード枚数", selection: $count) { ForEach([5, 10, 20, 30], id: \.self) { Text("\($0)枚").tag($0) } }
                        }.padding(.top, 12)
                    }
                }
            }
            if generating {
                ProgressView("ことばを探しています")
                Button("生成をキャンセル") { cancelGeneration() }.frame(minHeight: 44)
            } else { PrimaryButton("かるたを作る", icon: "sparkles", action: generate).disabled(!canGenerate) }
            Text("収録辞書から選びます。意味・出典は未検証です。候補が足りない場合は、見つかった枚数だけ表示します。").font(.caption).foregroundStyle(SnaptaTheme.ink.opacity(0.6))
        }
    }
    private var review: some View {
        VStack(spacing: 16) {
            if let result {
                HStack { Text("\(drafts.count)枚見つかりました / 希望\(result.requested)枚"); Spacer(); Text("採用 \(accepted.count)枚") }.font(.subheadline)
                if !drafts.isEmpty { Text("意味・出典は未検証です。タップで内容を確認できます。").font(.caption).foregroundStyle(SnaptaTheme.vermilion) }
                if drafts.isEmpty {
                    PaperPanel { Text(language == "ja" ? "関連する収録語が見つかりませんでした。植物・自然・気象・建築・文化・地学のテーマを試してみよう。" : "この辞書には英語の収録語がありません。日本語を選んでください。") }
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
                    Text(current.candidate.reason).font(.caption).foregroundStyle(SnaptaTheme.moss)
                    HStack {
                        Button("Undo", systemImage: "arrow.uturn.backward", action: undo).disabled(history.isEmpty)
                        Button("除外", systemImage: "xmark") { decide(current.id, accepted: false) }
                        Button("採用", systemImage: "checkmark") { decide(current.id, accepted: true) }
                    }.buttonStyle(.bordered).controlSize(.large)
                } else if !drafts.isEmpty {
                    Text("候補を確認しました").font(.headline)
                    Button("Undo", systemImage: "arrow.uturn.backward", action: undo).frame(minHeight: 44).disabled(history.isEmpty)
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
                DisclosureGroup("使った手がかり・モデル") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(result.retrievalMethod)
                        if let count = result.dictionaryCount { Text("検索対象: \(count.formatted())語") }
                        if let current, let predicted = current.candidate.categoryPrediction {
                            Text("分類（試験モデル）: \(predicted)、分類スコア \((current.candidate.categoryScore ?? 0).formatted(.number.precision(.fractionLength(3))))")
                        }
                        ForEach(result.notices, id: \.self) { Text($0) }
                        if !result.photoClues.isEmpty { Text("写真の手がかり: " + result.photoClues.joined(separator: "、")) }
                        Text("マルチモーダルモデルが未導入の場合、写真は自動設定しません。候補の確認または写真追加ができます。")
                        Button("公開カードの画像候補を探す（通信あり）") {
                            Task { await publicImages.load(); addPublicImageCandidates() }
                        }.frame(minHeight: 44)
                        if publicImages.loading { ProgressView() }
                        if let message = publicImages.message { Text(message) }
                    }.font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                }
                if !drafts.isEmpty {
                    Menu {
                        Button("新しいフォルダ") { saveFolderID = nil }
                        ForEach(store.folders) { folder in Button(folder.name) { saveFolderID = folder.id } }
                    } label: { Label(store.folders.first { $0.id == saveFolderID }?.name ?? "新しいフォルダ", systemImage: "folder").frame(minHeight: 44) }
                    if saveFolderID == nil { TextField("フォルダ名", text: $folderName).textFieldStyle(.roundedBorder).frame(minHeight: 44) }
                    PrimaryButton("フォルダに保存", icon: "folder.badge.plus", action: save).disabled(accepted.isEmpty || (saveFolderID == nil && folderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                    if !playable.isEmpty {
                        PrimaryButton("すぐ遊ぶ（\(playable.count)枚）", icon: "play.fill") { showsGame = true }.disabled(playable.count < KarutaGameViewModel.minimumCardCount)
                    }
                    if playable.count < KarutaGameViewModel.minimumCardCount { Text("写真のあるカードが2枚そろうと遊べます。「探してみよう」は写真を追加して完成させよう。").font(.caption) }
                    if let savedMessage { Text(savedMessage).foregroundStyle(SnaptaTheme.moss).accessibilityAddTraits(.updatesFrequently) }
                }
            }
        }
    }
    private func generate() {
        cancelGeneration(); error = nil; generating = true; let id = UUID(); generationID = id
        let context = method == .collection ? contextCards.map { $0.word + " " + $0.meaningText + " " + $0.categoryText } : []
        let request = GenerationRequest(theme: method == .theme ? theme : "", language: language, difficulty: difficulty == 0 ? nil : difficulty,
                                        count: count, photograph: nil,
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
                self.error = error.localizedDescription; generating = false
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
        savedFolderID = id; savedMessage = "\(accepted.count)枚を保存しました。写真のないカードもCollectionから完成させられます。"
    }
}
