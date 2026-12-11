import SwiftUI

/// Keeps the original home and karuta screens reachable without adding navigation tabs.
struct PlayHubScreen: View {
    @ObservedObject var flow: LearningFlow
    let start: () -> Void
    let openNotebook: () -> Void
    let startLearning: () -> Void
    var collection: CollectionStore? = nil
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
                if flow.learnedEntries.isEmpty {
                    ScrollView {
                        VStack(spacing: 24) {
                            ScreenHeader(title: "カルタ")
                            PaperPanel {
                                VStack(spacing: 16) {
                                    Text("公式カード").font(SnaptaTheme.mincho(22, weight: .semibold))
                                    Text("32枚")
                                    PrimaryButton("遊ぶ", icon: "play.fill") { starterGame = true }
                                }
                            }
                        }.padding(20)
                    }
                } else { KarutaLandingScreen(flow: flow, start: start) }
            }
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
