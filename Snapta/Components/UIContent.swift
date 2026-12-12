import SwiftUI

/// Reuses native buttons and the existing tint; the visible icon has a full 44pt target.
struct IconAction: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    init(_ title: String, systemImage: String, action: @escaping () -> Void) {
        self.title = title; self.systemImage = systemImage; self.action = action
    }
    var body: some View {
        Button(action: action) { Image(systemName: systemImage).dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
            .accessibilityLabel(title).help(title)
    }
}

private struct SpeechSettingsKey: EnvironmentKey { static let defaultValue: (KarutaEntry?) -> Void = { _ in } }

private struct ControlsHelpKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
extension EnvironmentValues {
    var openSpeechSettings: (KarutaEntry?) -> Void {
        get { self[SpeechSettingsKey.self] }
        set { self[SpeechSettingsKey.self] = newValue }
    }
    var openControlsHelp: () -> Void {
        get { self[ControlsHelpKey.self] }
        set { self[ControlsHelpKey.self] = newValue }
    }
}

struct ControlsTutorial: View {
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0
    @State private var moved = false
    private let titles = ["右で保存", "つくる", "聞いて、とる"]
    private let icons = ["rectangle.portrait.on.rectangle.portrait", "camera", "speaker.wave.2"]
    var body: some View {
        NavigationStack {
            JapaneseBackground {
                VStack(spacing: 32) {
                    Spacer()
                    Image(systemName: icons[page]).font(.system(size: 84)).foregroundStyle(SnaptaTheme.indigo)
                        .frame(height: 160).offset(x: page == 0 && moved ? 50 : 0)
                        .rotationEffect(.degrees(page == 0 && moved ? 10 : 0))
                        .accessibilityHidden(true)
                    Text(titles[page]).font(SnaptaTheme.mincho(26, weight: .semibold)).multilineTextAlignment(.center)
                    Text(page == 0 ? "ボタンでも保存" : page == 1 ? "写真は自分だけに保存" : "聞き直せます")
                        .font(.body).multilineTextAlignment(.center)
                    HStack { ForEach(0..<3) { index in Circle().fill(index == page ? SnaptaTheme.indigo : SnaptaTheme.indigo.opacity(0.2)).frame(width: 8, height: 8) } }.accessibilityLabel("\(page + 1) / 3")
                    Spacer()
                    PrimaryButton(page == 2 ? "はじめる" : "次へ") { if page == 2 { close() } else { page += 1 } }
                }.padding(24).frame(maxWidth: SnaptaSpacing.maxContentWidth).frame(maxWidth: .infinity)
            }.toolbar { ToolbarItem(placement: .cancellationAction) { IconAction("閉じる", systemImage: "xmark", action: close) } }
            .task(id: page) {
                moved = false
                guard page == 0, !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1).repeatCount(4, autoreverses: true)) { moved = true }
            }
        }.tint(SnaptaTheme.indigo)
    }
}

/// Display names only. The ranking modes, language identifiers and persisted folder names stay unchanged.
enum UICopy {
    static func cardFilter(_ value: String) -> String {
        switch value { case "完成済み": "完成"; case "探してみよう": "写真なし"; default: value }
    }
    static func feed(_ value: String) -> String {
        switch value { case "For You": "おすすめ"; case "Trending": "人気"; case "New": "新着"; default: value }
    }
    static func language(_ value: String) -> String {
        switch value { case "ja", "ja-JP", "日本語": "日本語"; case "en", "en-US", "English": "英語"; default: value }
    }
    static func folder(_ value: String) -> String { value == "Saved" ? "保存済み" : value }
    static func sourceStatus(_ value: String?) -> String {
        switch value {
        case "verified": "確認済み"
        case "dictionary_imported_needs_review": "辞書から取り込み・未確認"
        case "manually_authored_unverified": "作成内容を未確認"
        default: "未確認"
        }
    }
    static func imageStatus(_ value: String?) -> String {
        switch value { case "unresolved": "未設定"; case "resolved", "matched", "resolved_by_user": "設定済み"; default: "未確認" }
    }
    static func photoAssessment(_ value: PhotoAssessment?) -> String {
        guard let value else { return "この写真を使いますか？" }
        switch value.tier {
        case .automatic, .candidate: return "意味に合う写真か確認してください。"
        case .discovery: return "関連性は低めです。この写真も使えます。"
        }
    }
}
