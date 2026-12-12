import SwiftUI

struct ScreenHeader: View {
    let title: String
    var subtitle: String = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(SnaptaTheme.mincho(28, weight: .semibold)).foregroundStyle(SnaptaTheme.ink)
                .lineLimit(1).minimumScaleFactor(0.72)
            if !subtitle.isEmpty { Text(subtitle).font(.system(size: 14, weight: .medium)).foregroundStyle(SnaptaTheme.ink.opacity(0.58))
                .fixedSize(horizontal: false, vertical: true) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HomeTabScreen: View {
    @ObservedObject var flow: LearningFlow
    let openKaruta: () -> Void
    let openNotebook: () -> Void
    let startLearning: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                ScreenHeader(title: "今日")

                if flow.hasUnregisteredWords {
                    PaperPanel {
                    VStack(spacing: 22) {
                        VStack(spacing: 7) {
                            Text(flow.currentEntry.reading)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(SnaptaTheme.ink.opacity(0.48))
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Text(flow.word)
                                .font(SnaptaTheme.mincho(48, weight: .semibold))
                                .tracking(5)
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)
                        }

                        PrimaryButton("探す", icon: "camera.fill") {
                            startLearning()
                        }
                    }
                    }
                } else {
                    EmptyState(icon: "checkmark.circle.fill", text: "すべて保存しました")
                }

            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 30)
        }
    }
}

struct HomeLearningFlowScreen: View {
    private enum Step { case meaning, photo }

    @ObservedObject var flow: LearningFlow
    let close: () -> Void
    @State private var step: Step = .meaning
    @State private var meaning = ""
    @State private var image: UIImage?
    @State private var pickerSource: PickerSource?
    @State private var completed = false
    @FocusState private var meaningFocused: Bool

    private var trimmedMeaning: String {
        meaning.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        JapaneseBackground {
            VStack(spacing: 0) {
                header
                ScrollView {
                    PaperPanel {
                        VStack { if step == .meaning { meaningStep } else { photoStep }; StorageFailureNotice(flow: flow) }
                    }
                    .frame(maxWidth: SnaptaSpacing.maxContentWidth)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, SnaptaSpacing.screen)
                    .padding(.top, SnaptaSpacing.section)
                    .padding(.bottom, SnaptaSpacing.section)
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .overlay {
                if completed {
                    Label("保存しました", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24).padding(.vertical, 18)
                        .background(SnaptaTheme.indigo, in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .sheet(item: $pickerSource) { source in
            ImagePicker(sourceType: source.uiSource, image: $image) { _ in pickerSource = nil }
                .ignoresSafeArea(edges: source == .camera ? .all : [])
        }
    }

    private var header: some View {
        ZStack {
            Text(step == .meaning ? "意味" : "写真")
                .font(SnaptaTheme.mincho(20, weight: .semibold))
                .foregroundStyle(SnaptaTheme.indigo)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 82)
            HStack {
                Button {
                    if step == .photo && image == nil {
                        step = .meaning
                    } else {
                        close()
                    }
                } label: {
                    Label("戻る", systemImage: "chevron.left").labelStyle(.iconOnly).accessibilityLabel("戻る")
                        .lineLimit(1)
                        .frame(minWidth: 62, minHeight: 44)
                }
                Spacer()
            }
        }
        .frame(minHeight: 48)
        .padding(.horizontal, 8)
        .background(SnaptaTheme.paper.opacity(0.94))
    }

    private var meaningStep: some View {
        VStack(spacing: 0) {
            WordCard(word: flow.word, reading: flow.currentEntry.reading)
                .padding(.bottom, SnaptaSpacing.section)
            TextField("入力", text: $meaning, axis: .vertical)
                .textFieldStyle(.plain)
                .accessibilityLabel("意味")
                .lineLimit(4...7)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, minHeight: 120, idealHeight: 140, alignment: .topLeading)
                .background(Color.clear)
                .focused($meaningFocused)
                .submitLabel(.done)
                .onSubmit { meaningFocused = false }
                .background(SnaptaTheme.paper)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(SnaptaTheme.line))
                .padding(.bottom, SnaptaSpacing.screen)

            PrimaryButton("次へ") {
                meaningFocused = false
                meaning = trimmedMeaning
                step = .photo
            }
            .disabled(trimmedMeaning.isEmpty)
            .opacity(trimmedMeaning.isEmpty ? 0.4 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard meaningFocused else { return }
            dismissMeaningKeyboard()
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                IconAction("閉じる", systemImage: "xmark") { dismissMeaningKeyboard() }
            }
        }
    }

    private func dismissMeaningKeyboard() {
        meaningFocused = false
    }

    private var photoStep: some View {
        VStack(spacing: 20) {
            Text(flow.word)
                .font(SnaptaTheme.mincho(34, weight: .semibold))
                .foregroundStyle(SnaptaTheme.indigo)

            if let image {
                Text(meaning).font(.system(size: 16, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxHeight: 330)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                PrimaryButton("保存", icon: "checkmark") { save(image) }
                    .disabled(completed)
                Button("撮り直す") { openCamera() }.frame(minHeight: 44)
            } else {
                PrimaryButton("撮る", icon: "camera.fill", action: openCamera)
                Button { pickerSource = .library } label: {
                    Label("写真", systemImage: "photo.on.rectangle").labelStyle(.iconOnly)
                        .font(.system(size: 17, weight: .bold))
                        .frame(maxWidth: .infinity).frame(height: 54)
                        .foregroundStyle(SnaptaTheme.indigo)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(SnaptaTheme.indigo.opacity(0.4)))
                }
            }
        }
    }

    private func openCamera() {
        pickerSource = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .library
    }

    private func save(_ image: UIImage) {
        guard !completed else { return }
        guard flow.registerCurrentWord(userMeaning: meaning, image: image) else { return }
        withAnimation(.easeOut(duration: 0.2)) { completed = true }
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            close()
        }
    }
}

struct KarutaLandingScreen: View {
    @ObservedObject var flow: LearningFlow
    let start: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                ScreenHeader(title: "カルタ")

                PaperPanel {
                    VStack(spacing: 24) {
                        ZStack {
                            Circle().fill(SnaptaTheme.indigo.opacity(0.1)).frame(width: 92, height: 92)
                            Image(systemName: "rectangle.stack.fill")
                                .font(.system(size: 40))
                                .foregroundStyle(SnaptaTheme.indigo)
                        }

                        VStack(spacing: 7) {
                            Text(flow.learnedEntries.isEmpty ? "カードはありません" : "\(flow.learnedEntries.count)枚")
                                .font(SnaptaTheme.mincho(22, weight: .semibold))
                        }

                        PrimaryButton("あそぶ", icon: "play.fill", action: start)
                            .disabled(flow.learnedEntries.count < KarutaGameViewModel.minimumCardCount)
                            .opacity(flow.learnedEntries.count < KarutaGameViewModel.minimumCardCount ? 0.4 : 1)
                    }
                }
            }
            .padding(20)
        }
    }
}

struct NotebookScreen: View {
    private enum Mode: String, CaseIterable { case list = "リスト", cards = "カード" }
    @ObservedObject var flow: LearningFlow
    @State private var selected: KarutaEntry?
    @State private var mode: Mode = .list
    @State private var cardIndex = 0
    @State private var showsMeaning = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: SnaptaSpacing.related) {
                ScreenHeader(title: "単語帳")
                Picker("表示方法", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0 == .list ? "一覧" : "札").tag($0) }
                }.pickerStyle(.segmented).frame(minHeight: 44)
            }
            .frame(maxWidth: SnaptaSpacing.maxContentWidth)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, SnaptaSpacing.screen)
            .padding(.top, SnaptaSpacing.screen)
            .padding(.bottom, SnaptaSpacing.related)

            if flow.learnedEntries.isEmpty {
                EmptyState(icon: "book.closed", text: "カードはありません").padding(20)
            } else if mode == .list {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(flow.learnedEntries) { entry in
                            Button { selected = entry } label: { NotebookListRow(entry: entry) }.buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: SnaptaSpacing.maxContentWidth)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, SnaptaSpacing.screen)
                    .padding(.vertical, SnaptaSpacing.related)
                }
            } else {
                GeometryReader { proxy in
                    let imageHeight = min(max(proxy.size.height * 0.34, 180), 260)

                    VStack(spacing: SnaptaSpacing.compact) {
                        Text("\(min(cardIndex, flow.learnedEntries.count - 1) + 1) / \(flow.learnedEntries.count)")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(SnaptaTheme.ink.opacity(0.5))
                            .frame(maxWidth: .infinity)

                        NotebookStudyCard(
                            entry: flow.learnedEntries[min(cardIndex, flow.learnedEntries.count - 1)],
                            imageHeight: imageHeight,
                            showsMeaning: $showsMeaning,
                            previous: { moveCard(-1) },
                            next: { moveCard(1) }
                        )

                        HStack(spacing: SnaptaSpacing.related) {
                            notebookNavigationButton("前へ", icon: "chevron.left", action: { moveCard(-1) })
                            notebookNavigationButton("次へ", icon: "chevron.right", action: { moveCard(1) })
                        }
                    }
                    .padding(.horizontal, SnaptaSpacing.screen)
                    .padding(.top, 4)
                    .padding(.bottom, SnaptaSpacing.compact)
                    .frame(maxWidth: SnaptaSpacing.maxContentWidth)
                    .frame(maxWidth: .infinity, maxHeight: LayoutMetrics.length(proxy.size.height), alignment: .top)
                }
            }
        }
        .sheet(item: $selected) { entry in
            WordDetailScreen(flow: flow, entryID: entry.id, close: { selected = nil })
        }
        .onChange(of: mode) { _, _ in showsMeaning = false }
    }

    private func moveCard(_ offset: Int) {
        let count = flow.learnedEntries.count
        guard count > 0 else { return }
        withAnimation(.easeOut(duration: 0.18)) {
            cardIndex = (cardIndex + offset + count) % count
            showsMeaning = false
        }
    }

    private func notebookNavigationButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).labelStyle(.iconOnly).accessibilityLabel(title)
                .font(.system(size: 15, weight: .bold))
                .lineLimit(2)
                .minimumScaleFactor(0.72)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: SnaptaSpacing.controlHeight)
                .foregroundStyle(SnaptaTheme.indigo)
                .background(SnaptaTheme.paperLight)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(SnaptaTheme.indigo.opacity(0.3)))
        }
        .buttonStyle(.plain)
    }
}

private struct NotebookListRow: View {
    let entry: KarutaEntry
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                SnaptaTheme.moss.opacity(0.12)
                if let image = entry.image { Image(uiImage: image).resizable().scaledToFill() }
                else { Image(systemName: entry.symbol).foregroundStyle(SnaptaTheme.indigo) }
            }.frame(width: 58, height: 58).clipped().clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.reading).font(.system(size: 14, weight: .medium))
                    .foregroundStyle(SnaptaTheme.ink.opacity(0.48)).lineLimit(1).minimumScaleFactor(0.7)
                Text(entry.word).font(SnaptaTheme.mincho(25, weight: .semibold))
                    .foregroundStyle(SnaptaTheme.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").foregroundStyle(SnaptaTheme.ink.opacity(0.3))
        }.padding(12).frame(maxWidth: .infinity, minHeight: 82).background(SnaptaTheme.paperLight)
            .clipShape(RoundedRectangle(cornerRadius: 5)).overlay(RoundedRectangle(cornerRadius: 5).stroke(SnaptaTheme.line))
    }
}

private struct NotebookStudyCard: View {
    let entry: KarutaEntry
    let imageHeight: CGFloat
    @Binding var showsMeaning: Bool
    let previous: () -> Void
    let next: () -> Void

    var body: some View {
        Button { withAnimation(.easeOut(duration: 0.16)) { showsMeaning.toggle() } } label: {
                VStack(spacing: 0) {
                    VStack(spacing: 4) {
                        Text(entry.reading).font(.system(size: 18, weight: .semibold)).foregroundStyle(SnaptaTheme.ink.opacity(0.5))
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(entry.word).font(SnaptaTheme.mincho(44, weight: .semibold)).foregroundStyle(SnaptaTheme.indigo)
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }
                    .padding(.bottom, SnaptaSpacing.related)
                    ZStack {
                        Group {
                            if let image = entry.image {
                                Image(uiImage: image).resizable().scaledToFill()
                            } else {
                                ZStack {
                                    SnaptaTheme.moss.opacity(0.12)
                                    Image(systemName: entry.symbol)
                                        .font(.system(size: 58, weight: .light))
                                        .foregroundStyle(SnaptaTheme.indigo.opacity(0.65))
                                }
                            }
                        }
                        .opacity(showsMeaning ? 0 : 1)

                        Text(entry.meaningText)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(SnaptaTheme.ink)
                            .multilineTextAlignment(.center)
                            .lineSpacing(7)
                            .minimumScaleFactor(0.75)
                            .padding(SnaptaSpacing.card)
                            .opacity(showsMeaning ? 1 : 0)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: imageHeight)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(.horizontal, SnaptaSpacing.card)
                .padding(.vertical, SnaptaSpacing.screen)
                .frame(maxWidth: .infinity)
                    .background(SnaptaTheme.paperLight).clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(SnaptaTheme.line))
            }
            .buttonStyle(.plain)
            .accessibilityHint("タップで写真と意味を切り替え")
            .frame(maxWidth: SnaptaSpacing.maxContentWidth)
            .gesture(DragGesture(minimumDistance: 28).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                value.translation.width < 0 ? next() : previous()
            })
    }
}

struct WordDetailScreen: View {
    @ObservedObject var flow: LearningFlow
    let entryID: UUID
    let close: () -> Void
    @State private var editing = false
    @State private var confirmsDelete = false

    private var entry: KarutaEntry? { flow.entries.first(where: { $0.id == entryID }) }

    var body: some View {
        NavigationStack {
            JapaneseBackground {
                ScrollView {
                    if let entry { PaperPanel { NotebookDetailContent(entry: entry) }.padding(20) }
                }
            }
            .navigationTitle("詳細").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    IconAction("閉じる", systemImage: "xmark", action: close).accessibilityLabel("閉じる")
                }
                ToolbarItem(placement: .topBarTrailing) { IconAction("編集", systemImage: "pencil") { editing = true } }
            }
            .sheet(isPresented: $editing) {
                if let entry {
                    EditWordRecordScreen(flow: flow, entry: entry, close: { editing = false }, delete: {
                        editing = false
                        close()
                    })
                }
            }
        }
    }
}

private struct NotebookDetailContent: View {
    let entry: KarutaEntry

    var body: some View {
        VStack(spacing: 24) {
            Text(entry.word)
                .font(SnaptaTheme.mincho(46, weight: .semibold))
                .foregroundStyle(SnaptaTheme.indigo)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let image = entry.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .accessibilityLabel("\(entry.word)の写真")
            }

            Text(entry.meaningText)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(SnaptaTheme.ink)
                .multilineTextAlignment(.center)
                .lineSpacing(7)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct EditWordRecordScreen: View {
    @ObservedObject var flow: LearningFlow
    let entry: KarutaEntry
    let close: () -> Void
    let delete: () -> Void
    @State private var word: String
    @State private var reading: String
    @State private var meaning: String
    @State private var image: UIImage?
    @State private var pickerSource: PickerSource?
    @State private var confirmsDelete = false

    init(flow: LearningFlow, entry: KarutaEntry, close: @escaping () -> Void, delete: @escaping () -> Void) {
        self.flow = flow; self.entry = entry; self.close = close; self.delete = delete
        _word = State(initialValue: entry.word); _reading = State(initialValue: entry.reading)
        _meaning = State(initialValue: entry.meaningText); _image = State(initialValue: entry.image)
    }

    private var canSave: Bool {
        !word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !reading.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            JapaneseBackground {
                ScrollView {
                    VStack(spacing: 16) {
                        LabeledField(label: "言葉", placeholder: "言葉", text: $word)
                        LabeledField(label: "ふりがな", placeholder: "ふりがな", text: $reading)
                        LabeledField(label: "意味", placeholder: "意味", text: $meaning)
                        if let image {
                            Image(uiImage: image).resizable().scaledToFill().frame(height: 210).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                        }
                        Button { pickerSource = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .library } label: {
                            Label("写真", systemImage: "camera.fill").accessibilityLabel("写真を変更").frame(maxWidth: .infinity).frame(height: 46)
                        }
                        StorageFailureNotice(flow: flow)
                        PrimaryButton("保存") {
                            guard flow.updateEntry(id: entry.id, word: word, reading: reading, meaning: meaning, image: image) else { return }
                            close()
                        }.disabled(!canSave).opacity(canSave ? 1 : 0.4)
                        Button(role: .destructive) { confirmsDelete = true } label: { Image(systemName: "trash").frame(width: 44, height: 44) }.accessibilityLabel("削除")
                            .font(.system(size: 14, weight: .medium)).padding(.top, 18).frame(minHeight: 44)
                    }.padding(20)
                }
            }
            .navigationTitle("編集").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { IconAction("やめる", systemImage: "xmark", action: close) } }
            .sheet(item: $pickerSource) { source in
                ImagePicker(sourceType: source.uiSource, image: $image) { _ in pickerSource = nil }
                    .ignoresSafeArea(edges: source == .camera ? .all : [])
            }
            .confirmationDialog("削除しますか？", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("削除", role: .destructive) { if flow.deleteRecord(id: entry.id) { delete() } }
                Button("やめる", role: .cancel) {}
            }
        }
    }
}

private struct InfoBlock: View {
    let title: String; let text: String
    var body: some View { VStack(alignment: .leading, spacing: 6) { Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(SnaptaTheme.moss); Text(text).font(.system(size: 16)).lineSpacing(4) }.frame(maxWidth: .infinity, alignment: .leading).padding(14).background(SnaptaTheme.paper) }
}

struct WordLibraryScreen: View {
    @ObservedObject var flow: LearningFlow
    @State private var category = "すべて"
    private let categories = ["すべて", "国語", "理科", "社会", "算数・数学", "身の回り"]
    var filtered: [KarutaEntry] { category == "すべて" ? flow.entries : flow.entries.filter { $0.categoryText == category } }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ScreenHeader(title: "探す")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { ForEach(categories, id: \.self) { item in Button { category = item } label: { Text(item).font(.system(size: 13, weight: .bold)).padding(.horizontal, 14).frame(minHeight: 44).foregroundStyle(category == item ? .white : SnaptaTheme.indigo).background(category == item ? SnaptaTheme.indigo : SnaptaTheme.paperLight).clipShape(Capsule()) } } }
                }
                ForEach(filtered) { entry in
                    PaperPanel {
                        VStack(spacing: 12) {
                            Text(entry.categoryText).font(.system(size: 11, weight: .bold)).tracking(2).foregroundStyle(SnaptaTheme.vermilion)
                            Text(entry.reading).font(.system(size: 12, weight: .medium)).foregroundStyle(SnaptaTheme.ink.opacity(0.48))
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Text(entry.word).font(SnaptaTheme.mincho(29, weight: .semibold))
                            Text(entry.meaningText).font(.system(size: 14)).foregroundStyle(SnaptaTheme.ink.opacity(0.6)).multilineTextAlignment(.center)
                            Button { flow.select(entry); flow.go(.camera) } label: { Text("探す").font(.system(size: 14, weight: .bold)).frame(maxWidth: .infinity).frame(height: 44).foregroundStyle(SnaptaTheme.indigo).overlay(RoundedRectangle(cornerRadius: 7).stroke(SnaptaTheme.indigo.opacity(0.4))) }
                        }
                    }
                }
            }.padding(20)
        }
    }
}

struct AddWordFlowScreen: View {
    @ObservedObject var flow: LearningFlow
    let cancel: () -> Void
    let didAdd: () -> Void
    @State private var step = 1
    @State private var word = ""
    @State private var reading = ""
    @State private var meaning = ""
    @State private var image: UIImage?
    @State private var pickerSource: PickerSource?
    @State private var isSaving = false
    private enum Field: Hashable { case word, reading, meaning }
    @FocusState private var focusedField: Field?

    private var canContinue: Bool {
        step == 2
            ? !word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            : !meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                IconAction("閉じる", systemImage: "xmark", action: cancel)
                if step > 1 { IconAction("戻る", systemImage: "chevron.left") { focusedField = nil; step -= 1 } }
                Spacer()
                Text("\(step) / 4").font(.subheadline.weight(.bold))
            }.padding(20)
            ScrollView {
                PaperPanel {
                    VStack(spacing: 20) {
                        if step < 4 { Text(stepTitle)
                            .font(SnaptaTheme.mincho(26, weight: .semibold))
                            .foregroundStyle(SnaptaTheme.indigo)
                            .multilineTextAlignment(.center) }
                        if step == 2 {
                            TextField("入力", text: $word)
                                .font(.title2).padding().background(SnaptaTheme.paper)
                                .focused($focusedField, equals: .word)
                                .submitLabel(.done).onSubmit { dismissInputKeyboard() }
                                .accessibilityLabel("言葉を入力")
                            DisclosureGroup("読み") {
                                TextField("ふりがなを入力", text: $reading)
                                    .font(.body).padding().background(SnaptaTheme.paper)
                                    .focused($focusedField, equals: .reading)
                                    .submitLabel(.done).onSubmit { dismissInputKeyboard() }
                                    .accessibilityLabel("ふりがなを入力")
                            }.frame(minHeight: 44)
                        } else if step == 3 {
                            Text(word).font(SnaptaTheme.mincho(30, weight: .semibold))
                                .multilineTextAlignment(.center)
                            TextField("入力", text: $meaning, axis: .vertical)
                                .lineLimit(3...5).padding().background(SnaptaTheme.paper)
                                .focused($focusedField, equals: .meaning)
                                .submitLabel(.done)
                                .onSubmit { dismissInputKeyboard() }
                                .accessibilityLabel("意味を入力")
                        } else {
                            if let image {
                                Image(uiImage: image).resizable().scaledToFit()
                                    .frame(maxHeight: 280)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .accessibilityLabel("撮った写真")
                            }
                            if step == 1 {
                                if image == nil {
                                    PrimaryButton("選ぶ", icon: "photo") { pickerSource = .library }.accessibilityLabel("写真を選ぶ")
                                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                        IconAction("撮る", systemImage: "camera.fill", action: openCamera)
                                    }
                                } else {
                                    PrimaryButton("次へ") { step = 2 }
                                    Button("撮り直す", action: openCamera).frame(minHeight: 44)
                                }
                            } else {
                                Text(word).font(SnaptaTheme.mincho(30, weight: .semibold))
                                    .multilineTextAlignment(.center)
                                Label("自分だけ", systemImage: "lock").accessibilityLabel("自分だけに保存").font(.subheadline).foregroundStyle(SnaptaTheme.moss)
                                Text(meaning).font(.body).lineSpacing(4)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                StorageFailureNotice(flow: flow)
                                PrimaryButton("保存", icon: "plus") {
                                    guard let image, !isSaving else { return }
                                    isSaving = true
                                    // Reuse the existing storage and timestamp (learnedAt).
                                    guard flow.addEntry(word: word, reading: reading, imageTitle: word, meaning: meaning, image: image) else { isSaving = false; return }
                                    didAdd()
                                }.disabled(image == nil || isSaving).accessibilityIdentifier("create.save")
                            }
                        }
                        if step == 2 || step == 3 {
                            PrimaryButton("次へ") {
                                focusedField = nil
                                word = word.trimmingCharacters(in: .whitespacesAndNewlines)
                                reading = reading.trimmingCharacters(in: .whitespacesAndNewlines)
                                meaning = meaning.trimmingCharacters(in: .whitespacesAndNewlines)
                                step += 1
                            }.disabled(!canContinue).opacity(canContinue ? 1 : 0.4)
                        }
                    }
                }.padding(20)
            }
        }
        .sheet(item: $pickerSource) { source in
            ImagePicker(sourceType: source.uiSource, image: $image) { _ in
                pickerSource = nil
            }
            .ignoresSafeArea(edges: source == .camera ? .all : [])
        }
    }

    private func dismissInputKeyboard() {
        meaning = meaning.trimmingCharacters(in: .whitespacesAndNewlines)
        focusedField = nil
    }

    private func openCamera() {
        pickerSource = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .library
    }

    private var stepTitle: String {
        switch step {
        case 1: "写真"
        case 2: "ことば"
        case 3: "意味"
        default: "確認"
        }
    }


}

struct EmptyState: View {
    let icon: String; let text: String
    var body: some View { VStack(spacing: 14) { Image(systemName: icon).font(.system(size: 42)).foregroundStyle(SnaptaTheme.indigo.opacity(0.5)); Text(text).font(.system(size: 15, weight: .medium)).foregroundStyle(SnaptaTheme.ink.opacity(0.55)) }.frame(maxWidth: .infinity).padding(.vertical, 70).background(SnaptaTheme.paperLight).clipShape(RoundedRectangle(cornerRadius: 7)) }
}

#if DEBUG
extension AddWordFlowScreen {
    static func copyReview(flow: LearningFlow, step: Int, entry: KarutaEntry) -> Self {
        var view = Self(flow: flow, cancel: {}, didAdd: {})
        view._step = State(initialValue: step)
        view._word = State(initialValue: step >= 3 ? entry.word : "")
        view._reading = State(initialValue: entry.reading)
        view._meaning = State(initialValue: step >= 4 ? entry.meaningText : "")
        view._image = State(initialValue: step > 1 ? entry.image : nil)
        return view
    }
}
extension HomeLearningFlowScreen {
    static func copyReview(flow: LearningFlow, photo: Bool) -> Self {
        var view = Self(flow: flow, close: {})
        view._step = State(initialValue: photo ? .photo : .meaning)
        view._meaning = State(initialValue: photo ? flow.currentEntry.meaningText : "")
        return view
    }
}
extension NotebookScreen {
    static func copyReview(flow: LearningFlow, cards: Bool) -> Self {
        var view = Self(flow: flow); view._mode = State(initialValue: cards ? .cards : .list); return view
    }
}
func copyReviewEdit(flow: LearningFlow, entry: KarutaEntry) -> some View {
    EditWordRecordScreen(flow: flow, entry: entry, close: {}, delete: {})
}
#endif
