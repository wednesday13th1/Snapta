import SwiftUI

/// All metadata stays in the card; only its presentation is folded and translated.
struct DictionaryInfoView: View {
    let entry: KarutaEntry
    var body: some View {
        DisclosureGroup("カード情報") {
            VStack(alignment: .leading, spacing: 16) {
                Text(entry.originTitle)
                if let theme = entry.generationTheme { LabeledContent("テーマ", value: theme) }
                if let creator = entry.remixCreator { LabeledContent("元カード", value: creator) }
                if entry.imageData != nil { LabeledContent("画像", value: entry.imageTitle) }
                if let word = entry.dictionaryEntry {
                    LabeledContent("確認状態", value: UICopy.sourceStatus(word.sourceStatus))
                    LabeledContent("公開", value: word.releaseApproved == true ? "承認済み" : "未承認")
                    LabeledContent("読み", value: (word.reading ?? "").isEmpty ? "未設定" : word.reading!)
                    if let readings = word.readingCandidates, !readings.isEmpty { LabeledContent("読みの候補", value: readings.joined(separator: "、")) }
                    LabeledContent("言語", value: UICopy.language(word.language ?? "ja"))
                    LabeledContent("カテゴリー", value: word.category ?? "未分類")
                    if word.categoryStatus != nil { LabeledContent("分類", value: word.categoryStatus == "weak_label" ? "仮分類" : word.categoryStatus == "unclassified" ? "未分類" : "未確認") }
                    LabeledContent("難易度", value: word.difficulty.map { $0 <= 1 ? "初級" : $0 == 2 ? "中級" : "上級" } ?? "未設定")
                    LabeledContent("辞書の画像", value: UICopy.imageStatus(word.imageStatus))
                    DisclosureGroup("関連情報") {
                        VStack(alignment: .leading, spacing: 12) {
                            if let tags = word.tags, !tags.isEmpty { LabeledContent("分類の手がかり", value: tags.joined(separator: "、")) }
                            if let words = word.relatedWords, !words.isEmpty { LabeledContent("関連語", value: words.joined(separator: "、")) }
                            if let features = word.visualFeatures, !features.isEmpty { LabeledContent("見た目", value: features.joined(separator: "、")) }
                            if let keywords = word.imageKeywords, !keywords.isEmpty { LabeledContent("画像の手がかり", value: keywords.joined(separator: "、")) }
                            if let hint = word.discoveryHint { LabeledContent("ヒント", value: hint) }
                        }.padding(.vertical, 8)
                    }.frame(minHeight: 44)
                    Text("管理番号: " + word.id).textSelection(.enabled)
                    DisclosureGroup("出典・利用条件") {
                        VStack(alignment: .leading, spacing: 12) {
                            if let source = word.source { Text(describe(source)).textSelection(.enabled) }
                            if let license = word.license { Text("利用条件: " + describe(license)).textSelection(.enabled) }
                            if let url = word.licenseURL { Text(url).textSelection(.enabled) }
                        }.padding(.vertical, 8)
                    }.frame(minHeight: 44)
                }
            }.font(.body).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
        }.frame(minHeight: 44)
    }
    private func describe(_ metadata: JSONMetadata) -> String {
        switch metadata {
        case .string(let value): return value
        case .number(let value): return value.formatted()
        case .bool(let value): return value ? "あり" : "なし"
        case .null: return "未設定"
        case .array(let values): return values.map(describe).joined(separator: "、")
        case .object(let values):
            let labels = ["name":"出典", "url":"参照先", "dumpDate":"取得日", "downloadPage":"取得元", "originalWord":"元の表記", "sourceTags":"元の分類", "verified":"確認", "license":"利用条件"]
            return values.keys.sorted().map { (labels[$0] ?? "その他") + ": " + describe(values[$0]!) }.joined(separator: "\n")
        }
    }
}
