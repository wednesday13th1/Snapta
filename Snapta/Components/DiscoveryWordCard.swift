import SwiftUI

/// Keeps the existing frame, paper, typography and card proportions for unfinished cards too.
struct DiscoveryWordCard: View {
    let entry: KarutaEntry
    var body: some View {
        KarutaCardView(entry: entry, border: SnaptaTheme.indigo)
            .overlay(alignment: .top) {
                if entry.needsDiscovery {
                    GeometryReader { geometry in
                        let size = LayoutMetrics.size(geometry.size)
                        VStack(spacing: 8) {
                            Image(systemName: "camera").font(.title)
                            Text("探してみよう").font(.headline)
                        }.multilineTextAlignment(.center).padding(12)
                            .frame(width: max(1, size.width - 18), height: max(1, size.height * 0.6 - 12))
                            .background(SnaptaTheme.paper).foregroundStyle(SnaptaTheme.indigo)
                            .padding(9)
                    }.accessibilityHidden(true)
                }
            }
            .accessibilityLabel("\(entry.word)、\(entry.reading)、\(entry.needsDiscovery ? "探してみよう。" + entry.meaningText + entry.discoveryHintText : "完成済み")")
            .accessibilityHint("タップで詳細と写真の追加")
    }
}

struct GenerationImageCandidate: Identifiable {
    var id: UUID
    var image: Data
    var title: String
    var sourceCardID: UUID?
}
