import SwiftUI

enum AppTab: String, CaseIterable {
    case home = "探す"
    case karuta = "カルタ"
    case add = "追加"
    case notebook = "カード"

    var icon: String {
        switch self {
        case .home: "sparkle.magnifyingglass"
        case .karuta: "rectangle.stack.fill"
        case .add: "plus"
        case .notebook: "book.closed.fill"
        }
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var dailyProgress: DailyProgressManager
    @StateObject private var flow: LearningFlow
    @StateObject private var collection = CollectionStore()
    @State private var selectedTab: AppTab = .home
    @State private var showAddFlow = false
    @State private var showHomeLearningFlow = false
    @State private var showAddedMessage = false
    @State private var addedEntryID: UUID?
    @AppStorage("snapta.interface.tutorial.v1") private var hasSeenControls = false
    @State private var showsControls = false
    @State private var showsSpeechSettings = false
    @State private var speechSettingsEntry: KarutaEntry?
    @State private var dailySummary: DailySummary?

    init() {
        let dailyProgress = DailyProgressManager()
        _dailyProgress = StateObject(wrappedValue: dailyProgress)
        _flow = StateObject(wrappedValue: LearningFlow(dailyProgress: dailyProgress))
    }

    var body: some View {
        JapaneseBackground {
            if flow.step == .today {
                tabContent
                    .safeAreaInset(edge: .bottom, spacing: 0) { BottomNavigation(selected: $selectedTab, showAdd: $showAddFlow) }
            } else {
                learningFlow
            }
        }
        .tint(SnaptaTheme.indigo)
        .environment(\.openControlsHelp, { showsControls = true })
        .environment(\.openSpeechSettings, { entry in speechSettingsEntry = entry; showsSpeechSettings = true })
        .sheet(isPresented: $showsSpeechSettings) { SpeechSettingsScreen(entry: speechSettingsEntry ?? flow.currentEntry) }
        .sheet(isPresented: Binding(get: { showsControls && dailySummary == nil }, set: { showsControls = $0 }), onDismiss: { hasSeenControls = true }) { ControlsTutorial { showsControls = false } }
        .task { if !hasSeenControls { showsControls = true } }
        .overlay(alignment: .top) {
            if flow.storageError != nil && !showAddFlow && !showHomeLearningFlow {
                StorageFailureNotice(flow: flow).padding(16).background(SnaptaTheme.paperLight).padding()
            } else if showAddedMessage {
                HStack(spacing: 16) {
                    Text("保存")
                    if let id = addedEntryID {
                        Button {
                            guard collection.deleteCollected([id]) else { return }
                            guard flow.deleteRecord(id: id) else { return }; addedEntryID = nil; showAddedMessage = false
                        } label: { Image(systemName: "arrow.uturn.backward").frame(width: 44, height: 44) }.accessibilityLabel("元に戻す")
                    }
                }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SnaptaTheme.indigo)
                    .padding(14).background(SnaptaTheme.paperLight, in: Capsule())
                    .padding(.top, 8)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .task(id: showAddedMessage) {
            guard showAddedMessage else { return }
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            showAddedMessage = false
        }
        .fullScreenCover(isPresented: $showAddFlow) {
            JapaneseBackground {
                AddEntryScreen(flow: flow, store: collection, close: { showAddFlow = false }) {
                    showAddFlow = false
                    addedEntryID = flow.currentEntryID
                    flow.selectNextUnregisteredWord()
                    flow.reset()
                    selectedTab = .notebook
                    showAddedMessage = true
                }
            }.tint(SnaptaTheme.indigo)
        }
        .fullScreenCover(isPresented: $showHomeLearningFlow) {
            HomeLearningFlowScreen(flow: flow, close: { showHomeLearningFlow = false })
                .tint(SnaptaTheme.indigo)
        }
        .alert(item: $dailySummary) { summary in
            Alert(
                title: Text("昨日の記録"),
                message: Text("\(summary.registeredCount)枚追加"),
                dismissButton: .default(Text("OK"))
            )
        }
        .alert("保存について", isPresented: Binding(get: { collection.error != nil }, set: { if !$0 { collection.error = nil } })) {
            Button("OK") { collection.error = nil }
        } message: { Text(collection.error ?? "") }
        .onAppear { checkDailyProgress() }
        .onChange(of: selectedTab) { _, tab in
            if tab == .home { checkDailyProgress() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { checkDailyProgress() }
        }
    }

    @ViewBuilder private var tabContent: some View {
        switch selectedTab {
        case .home:
            DiscoveryScreen(store: collection)
        case .karuta:
            PlayHubScreen(flow: flow, start: startKaruta, openNotebook: { selectedTab = .notebook }, startLearning: { showHomeLearningFlow = true }, collection: collection)
        case .add:
            Color.clear.onAppear { showAddFlow = true; selectedTab = .home }
        case .notebook:
            CollectionScreen(flow: flow, store: collection, discover: { selectedTab = .home })
        }
    }

    private var learningFlow: some View {
        VStack(spacing: 0) {
            FlowHeader(title: flow.step == .camera ? "探して撮る" : flow.step == .quiz ? "ことばかるた" : flow.step == .saved ? "言葉を知ろう" : "ことばの記録") {
                flow.reset()
            }
            Group {
                switch flow.step {
                case .today: EmptyView()
                case .camera: CameraScreen(flow: flow)
                case .saved: SavedScreen(flow: flow)
                case .quiz: QuizScreen(flow: flow, collection: collection)
                case .flashcards: FlashcardScreen(flow: flow)
                }
            }
            .id(flow.step)
            .transition(.opacity.combined(with: .offset(y: 8)))
        }
    }

    private func startKaruta() {
        guard let first = flow.learnedEntries.randomElement() else { return }
        flow.select(first)
        flow.go(.quiz)
    }

    private func checkDailyProgress(currentDate: Date = Date()) {
        if dailyProgress.checkForNewDay(currentDate: currentDate) {
            flow.refreshDailyWordForNewDay()
        }
        if let summary = dailyProgress.pendingSummary {
            dailySummary = summary
            dailyProgress.markSummaryAsShown()
        }
    }
}

private struct FlowHeader: View {
    let title: String
    let close: () -> Void
    var body: some View {
        ZStack {
            Text(title)
                .font(SnaptaTheme.mincho(20, weight: .semibold))
                .foregroundStyle(SnaptaTheme.indigo)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 58)
            HStack {
                Button(action: close) { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("閉じる")
                Spacer()
            }
        }
        .frame(minHeight: 48)
        .padding(.horizontal, 8)
        .background(SnaptaTheme.paper.opacity(0.94))
    }
}

struct BottomNavigation: View {
    @Binding var selected: AppTab
    @Binding var showAdd: Bool
    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            tab(.home)
            tab(.karuta)
            Button { showAdd = true } label: {
                VStack(spacing: 4) {
                    ZStack {
                        Circle().fill(SnaptaTheme.indigo).frame(width: 46, height: 46)
                        Image(systemName: "plus").font(.system(size: 21, weight: .bold)).foregroundStyle(.white)
                    }
                    Text("追加").font(.system(size: 11, weight: .bold)).foregroundStyle(SnaptaTheme.indigo)
                }.frame(maxWidth: .infinity, minHeight: 58)
            }.accessibilityLabel("新しい言葉を追加")
            tab(.notebook)
        }
        .padding(.top, 8)
        .padding(.horizontal, 4)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Rectangle().fill(SnaptaTheme.line).frame(height: 1) }
    }

    private func tab(_ tab: AppTab) -> some View {
        Button { selected = tab } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.icon).font(.system(size: 19, weight: .semibold)).frame(height: 26)
                Text(tab.rawValue).font(.system(size: 11, weight: selected == tab ? .bold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }.foregroundStyle(selected == tab ? SnaptaTheme.indigo : SnaptaTheme.ink.opacity(0.42))
                .frame(maxWidth: .infinity, minHeight: 58)
        }.accessibilityLabel(tab == .home ? "見つける" : tab == .notebook ? "コレクション" : tab.rawValue).accessibilityAddTraits(selected == tab ? .isSelected : [])
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            ContentView().previewDevice("iPhone SE (3rd generation)").previewDisplayName("Small iPhone")
            ContentView().previewDevice("iPhone 17 Pro").previewDisplayName("Standard iPhone")
            ContentView().previewDevice("iPhone 17 Pro Max").previewDisplayName("Large iPhone")
            ContentView().previewDevice("iPad Pro 11-inch (M4)").previewDisplayName("iPad")
            ContentView()
                .previewDevice("iPhone SE (3rd generation)")
                .environment(\.dynamicTypeSize, .accessibility3)
                .previewDisplayName("Small iPhone · Accessibility Large")
        }
    }
}
