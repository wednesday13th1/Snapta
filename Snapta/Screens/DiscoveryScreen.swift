import SwiftUI

struct DiscoveryScreen: View {
    @ObservedObject var store: CollectionStore
    @StateObject private var service = DiscoveryService()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mode = "For You"
    @State private var category = "すべて"
    @State private var language = "すべて"
    @State private var search = ""
    @State private var detail: PublicCard?
    @State private var destinationPicker = false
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
                ScreenHeader(title: "Discover", subtitle: "知らない言葉に出会い、集めよう。")
                TextField("単語を検索", text: $search).textFieldStyle(.roundedBorder)
                Picker("フィード", selection: $mode) {
                    ForEach(["For You", "Trending", "New"], id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented)
                HStack {
                    Menu {
                        Picker("カテゴリー", selection: $category) {
                            ForEach(["すべて"] + Array(Set(service.cards.map { $0.entry.categoryText })).sorted(), id: \.self) { Text($0).tag($0) }
                        }
                    } label: { Label(category == "すべて" ? "カテゴリー" : category, systemImage: "line.3.horizontal.decrease") }
                    Spacer()
                    Menu {
                        Picker("言語", selection: $language) {
                            ForEach(["すべて"] + Array(Set(service.cards.map(\.language))).sorted(), id: \.self) { Text($0).tag($0) }
                        }
                    } label: { Label(language == "すべて" ? "言語" : language, systemImage: "globe") }
                }.font(.subheadline)
                if service.loading { ProgressView().padding() }
                if let card = feed.first {
                    VStack(spacing: 12) {
                        KarutaCardView(entry: card.entry, border: SnaptaTheme.indigo)
                            .frame(width: 210, height: 290)
                            .offset(x: reduceMotion ? 0 : drag.width)
                            .rotationEffect(.degrees(reduceMotion ? 0 : Double(drag.width / 24)))
                            .onTapGesture { store.view(card); detail = card }
                            .onLongPressGesture { destinationPicker = true }
                            .simultaneousGesture(DragGesture(minimumDistance: 20)
                                .updating($drag) { value, state, _ in
                                    if abs(value.translation.width) > abs(value.translation.height) { state = value.translation }
                                }
                                .onEnded { value in
                                    guard abs(value.translation.width) > 80,
                                          abs(value.translation.width) > abs(value.translation.height) else { return }
                                    swipe(card, save: value.translation.width > 0)
                                })
                            .accessibilityHint("タップで詳細。下のボタンで保存・スキップできます")
                            .accessibilityAction(named: "保存") { swipe(card, save: true) }
                            .accessibilityAction(named: "スキップ") { swipe(card, save: false) }
                        Text(card.entry.meaningText).multilineTextAlignment(.center)
                        Text("\(card.language) · \(card.entry.categoryText) · \(card.creator)")
                            .font(.caption).foregroundStyle(SnaptaTheme.ink.opacity(0.6))
                        HStack(spacing: 24) {
                            Button { swipe(card, save: false) } label: { Label("スキップ", systemImage: "xmark") }
                            Button { swipe(card, save: true) } label: { Label("保存", systemImage: "bookmark.fill") }
                        }.buttonStyle(.bordered).controlSize(.large)
                    }.padding(.vertical, 8)
                } else if !service.loading {
                    PaperPanel {
                        VStack(spacing: 12) {
                            Image(systemName: "sparkle.magnifyingglass").font(.largeTitle)
                            Text(service.message ?? "この条件のカードはすべて見ました。絞り込みを変えてみよう。")
                                .multilineTextAlignment(.center)
                            Button("再読み込み") { Task { await service.load() } }
                        }
                    }
                }
                HStack {
                    Button { destinationPicker = true } label: { Label(store.destination.name, systemImage: "folder") }
                    Spacer()
                    Button { if store.undoSwipe() != nil { feedback = "元に戻しました" } } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                    }.disabled(store.undo == nil)
                }.font(.subheadline).frame(minHeight: 44)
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
        .sheet(item: $detail) { card in
            NavigationStack {
                JapaneseBackground {
                    ScrollView {
                        PaperPanel {
                            VStack(spacing: 16) {
                                WordMeaningContent(entry: card.entry)
                                Text("\(card.language) · \(card.creator)").font(.caption)
                            }
                        }.padding(20)
                    }
                }.navigationTitle("ことばの詳細").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("閉じる") { detail = nil } } }
            }.tint(SnaptaTheme.indigo)
        }
        .confirmationDialog("保存先フォルダ", isPresented: $destinationPicker, titleVisibility: .visible) {
            ForEach(store.folders) { folder in Button(folder.name) { store.chooseDestination(folder.id) } }
        }
    }
    private func swipe(_ card: PublicCard, save: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            if store.swipe(card, save: save) {
                feedback = save ? "\(store.destination.name) に保存しました" : "スキップしました"
                if save { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            }
        }
    }
}
