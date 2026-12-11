import SwiftUI

/// Keeps the existing frame, paper, typography and card proportions for unfinished cards too.
struct DiscoveryWordCard: View {
    let entry: KarutaEntry
    var body: some View {
        KarutaCardView(entry: entry, border: SnaptaTheme.indigo)
            .overlay(alignment: .top) {
                if entry.needsDiscovery {
                    GeometryReader { geometry in
                        VStack(spacing: 8) {
                            Image(systemName: "camera").font(.title)
                            Text("探してみよう").font(.headline)
                            Text(entry.meaningText).font(.caption).lineLimit(3)
                            Text(entry.discoveryHintText).font(.caption2).lineLimit(3)
                        }.multilineTextAlignment(.center).padding(12)
                            .frame(width: max(1, geometry.size.width - 18), height: max(1, geometry.size.height * 0.6 - 12))
                            .background(SnaptaTheme.paper).foregroundStyle(SnaptaTheme.indigo)
                            .padding(9)
                    }.accessibilityHidden(true)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if entry.creationMethod == .aiGenerated {
                    Text("AI作成").font(.caption2).padding(4).background(SnaptaTheme.paperLight, in: Capsule()).padding(7).foregroundStyle(SnaptaTheme.indigo)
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
