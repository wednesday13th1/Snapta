import SwiftUI

/// Keeps the original home and karuta screens reachable without adding navigation tabs.
struct PlayHubScreen: View {
    @ObservedObject var flow: LearningFlow
    let start: () -> Void
    let openNotebook: () -> Void
    let startLearning: () -> Void
    @State private var showsHome = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(showsHome ? "かるたへ" : "今日のことば", systemImage: showsHome ? "rectangle.stack" : "house") { showsHome.toggle() }
                Spacer()
            }.padding(.horizontal, 20).frame(minHeight: 44)
            if showsHome {
                HomeTabScreen(flow: flow, openKaruta: start, openNotebook: openNotebook, startLearning: startLearning)
            } else { KarutaLandingScreen(flow: flow, start: start) }
        }
    }
}
