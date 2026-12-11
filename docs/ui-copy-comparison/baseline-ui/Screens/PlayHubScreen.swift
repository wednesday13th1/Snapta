import SwiftUI

/// Keeps the original home and karuta screens reachable without adding navigation tabs.
struct PlayHubScreen: View {
    @ObservedObject var flow: LearningFlow
    let start: () -> Void
    let openNotebook: () -> Void
    let startLearning: () -> Void
    var collection: CollectionStore? = nil
    @StateObject private var speechPreparation = JapaneseSpeechService()
    @State private var showsHome = false
    @State private var starterGame = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(showsHome ? "カルタ" : "今日のカード", systemImage: showsHome ? "rectangle.stack" : "house") { showsHome.toggle() }.frame(minHeight: 44)
                Spacer()
            }.padding(.horizontal, 20).frame(minHeight: 44)
            if showsHome {
                HomeTabScreen(flow: flow, openKaruta: start, openNotebook: openNotebook, startLearning: startLearning)
            } else {
                if flow.learnedEntries.count < KarutaGameViewModel.minimumCardCount {
                    ScrollView {
                        VStack(spacing: 24) {
                            ScreenHeader(title: "カルタ")
                            PaperPanel {
                                VStack(spacing: 16) {
                                    DiscoveryWordCard(entry: OfficialStarterDeck.cards[0].entry).frame(width: 190, height: 250).accessibilityHidden(true)
                                    Text("公式カード").font(SnaptaTheme.mincho(22, weight: .semibold))
                                    Text("32枚")
                                    PrimaryButton("あそぶ", icon: "play.fill") { starterGame = true }
                                }
                            }
                        }.padding(20)
                    }
                } else { KarutaLandingScreen(flow: flow, start: start) }
            }
        }
        .task {
            guard !UserDefaults.standard.bool(forKey: "snapta.karuta.isMuted") else { return }
            let entries = flow.learnedEntries.isEmpty ? OfficialStarterDeck.cards.map(\.entry) : flow.learnedEntries
            await speechPreparation.prefetchMeanings(Array(entries.prefix(4)))
        }
        .fullScreenCover(isPresented: $starterGame) {
            JapaneseBackground {
                VStack {
                    HStack { Spacer(); IconAction("閉じる", systemImage: "xmark") { starterGame = false }.frame(minHeight: 44) }.padding(.horizontal, 20)
                    QuizScreen(flow: flow, entries: OfficialStarterDeck.cards.map(\.entry), collection: collection, onFinish: { starterGame = false })
                }
            }
        }
    }
}
