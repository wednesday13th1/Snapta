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
        Button(action: action) { Image(systemName: systemImage).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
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
    var body: some View {
        NavigationStack {
            JapaneseBackground {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        ScreenHeader(title: "カードを集めよう")
                        PaperPanel {
                            VStack(alignment: .leading, spacing: 24) {
                                tip("hand.draw", "右で保存、左でスキップ", "下のボタンでも操作できます。AI作成では右で採用、左で除外。")
                                tip("hand.tap", "タップで詳細", "意味、写真の追加、出典を確認できます。")
                                tip("hand.tap.fill", "長押しで操作", "フォルダやカードの編集・共有・選択。")
                                tip("play.fill", "写真がそろったら遊ぶ", "問題を聞いて札を横へ払います。VoiceOverでは札を選び、上へスワイプして回答。")
                                tip("camera", "探してみよう", "写真やイラストを追加して完成。写真は自動公開されません。")
                            }
                        }
                        PrimaryButton("はじめる", action: close)
                    }.padding(20).frame(maxWidth: SnaptaSpacing.maxContentWidth).frame(maxWidth: .infinity)
                }
            }.toolbar { ToolbarItem(placement: .cancellationAction) { IconAction("閉じる", systemImage: "xmark", action: close) } }
        }.tint(SnaptaTheme.indigo)
    }
    private func tip(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon).frame(width: 30).foregroundStyle(SnaptaTheme.indigo).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) { Text(title).font(.headline); Text(text).font(.body) }
        }
    }
}

/// Display names only. The ranking modes, language identifiers and persisted folder names stay unchanged.
enum UICopy {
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
