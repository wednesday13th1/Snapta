import SwiftUI

struct GeneratedCardEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entry: KarutaEntry
    let imageCandidates: [GenerationImageCandidate]
    let save: (KarutaEntry) -> Bool
    @State private var pickerSource: PickerSource?
    @State private var pickedImage: UIImage?
    @State private var pendingImage: UIImage?
    @State private var pendingData: Data?
    @State private var pendingSourceID: UUID?
    @State private var pendingImageTitle: String?
    @State private var assessment: PhotoAssessment?
    @State private var assessmentTask: Task<Void, Never>?
    @State private var assessing = false
    @State private var feedback: String?
    @State private var saveError = false

    init(entry: KarutaEntry, imageCandidates: [GenerationImageCandidate] = [], save: @escaping (KarutaEntry) -> Bool) {
        _entry = State(initialValue: entry); self.imageCandidates = imageCandidates; self.save = save
    }
    var body: some View {
        NavigationStack {
            JapaneseBackground {
                ScrollView {
                    VStack(spacing: 20) {
                        DiscoveryWordCard(entry: entry).frame(width: 240, height: 330)
                        Text(entry.originTitle).font(.caption).foregroundStyle(SnaptaTheme.moss)
                        PaperPanel {
                            VStack(alignment: .leading, spacing: 12) {
                                WordMeaningContent(entry: entry)
                                if let creator = entry.remixCreator { Text("元カード: " + creator).font(.caption) }
                                if entry.imageData != nil { Text(entry.imageTitle).font(.caption) }
                                if entry.dictionaryEntry?.meaningIsVerified != true {
                                    Text("辞書の意味・出典は未検証です。内容を確認して使ってください。").font(.caption).foregroundStyle(SnaptaTheme.vermilion)
                                }
                                if let word = entry.dictionaryEntry {
                                    Text(word.photographable == false ? "抽象的なことばです。意味を表すイラストや写真を選んでも大丈夫。" : entry.discoveryHintText).font(.subheadline)
                                    if word.categoryStatus == "weak_label" || word.categoryStatus == "unclassified" {
                                        Text(word.categoryStatus == "weak_label" ? "カテゴリーは仮分類です。" : "カテゴリーは未分類です。").font(.caption)
                                    }
                                    if word.releaseApproved == false { Text("この辞書項目は公開未承認です。").font(.caption) }
                                    if (word.reading ?? "").isEmpty { Text("読み: 未設定").font(.caption) }
                                    if word.difficulty == nil { Text("難易度: 未設定").font(.caption) }
                                    if !word.attributionText.isEmpty { Text(word.attributionText).font(.caption).textSelection(.enabled) }
                                    DisclosureGroup("辞書の情報") {
                                        Text("辞書ID: \(word.id)\n状態: \(word.sourceStatus ?? "unknown")\n画像: \(word.imageStatus ?? "unknown")").font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                                        if let data = try? JSONEncoder().encode(word.source ?? .null), let source = String(data: data, encoding: .utf8) { Text("出典: " + source).font(.caption) }
                                        if let data = try? JSONEncoder().encode(word.license ?? .null), let license = String(data: data, encoding: .utf8) { Text("利用条件: " + license).font(.caption) }
                                    }
                                }
                            }
                        }
                        if let pendingImage {
                            PaperPanel {
                                VStack(spacing: 12) {
                                    Image(uiImage: pendingImage).resizable().scaledToFit().frame(maxHeight: 220)
                                    if assessing { ProgressView("写真を確認中"); Button("確認を中止") { assessmentTask?.cancel(); self.pendingImage = nil; assessing = false }.frame(minHeight: 44) }
                                    else {
                                        Text(assessment?.message ?? "自動判定できませんでした。意味に合う写真か確認してください。").font(.subheadline)
                                        PrimaryButton("この写真を使う", icon: "checkmark") { confirmPhoto() }.disabled(pendingData == nil)
                                        Button("別の写真を選ぶ") { self.pendingImage = nil; pickerSource = .library }.frame(minHeight: 44)
                                        Button("使わずに戻る") { self.pendingImage = nil }.frame(minHeight: 44)
                                    }
                                }
                            }
                        }
                        if !imageCandidates.isEmpty && pendingImage == nil {
                            PaperPanel {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("画像候補").font(.headline)
                                    ScrollView(.horizontal) {
                                        HStack {
                                            ForEach(imageCandidates) { candidate in
                                                if let image = UIImage(data: candidate.image) {
                                                    Button { assess(image, sourceID: candidate.sourceCardID, sourceTitle: candidate.title) } label: {
                                                        VStack { Image(uiImage: image).resizable().scaledToFill().frame(width: 100, height: 90).clipped(); Text(candidate.title).font(.caption).lineLimit(2) }
                                                    }.buttonStyle(.plain).accessibilityLabel(candidate.title + "を確認")
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Menu {
                            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("カメラで撮る", systemImage: "camera") { pickerSource = .camera } }
                            Button("写真・イラストを選ぶ", systemImage: "photo") { pickerSource = .library }
                        } label: { Label(entry.imageData == nil ? "写真を追加" : "写真を変更", systemImage: "camera").frame(minHeight: 44) }
                        Text("写真は端末内で処理し、自動で公開しません。").font(.caption).foregroundStyle(SnaptaTheme.ink.opacity(0.6))
                        DisclosureGroup("内容を編集") {
                            VStack(spacing: 12) {
                                TextField("ことば", text: $entry.word).textFieldStyle(.roundedBorder)
                                TextField("読み", text: $entry.reading).textFieldStyle(.roundedBorder)
                                TextField("意味", text: Binding(get: { entry.meaningText }, set: { entry.meaning = $0 }), axis: .vertical).textFieldStyle(.roundedBorder)
                                TextField("メモ", text: Binding(get: { entry.note ?? "" }, set: { entry.note = $0 }), axis: .vertical).textFieldStyle(.roundedBorder)
                            }.padding(.vertical, 12)
                        }
                        if saveError { Text("保存できませんでした。変更内容を残したまま再試行できます。").foregroundStyle(SnaptaTheme.vermilion) }
                        PrimaryButton("内容を確認して保存", icon: "checkmark") {
                            entry.contentReviewedAt = .now
                            if entry.imageData != nil { entry.imageAssessment?.userConfirmed = true }
                            // An edit or newly selected photograph requires new consent before any publication.
                            entry.publicationConsentAt = nil
                            if save(entry) { dismiss() } else { saveError = true }
                        }.disabled(assessing || pendingImage != nil || entry.word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || entry.meaningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if let feedback { Text(feedback).font(.caption).accessibilityAddTraits(.updatesFrequently) }
                    }.padding(20).frame(maxWidth: SnaptaSpacing.maxContentWidth).frame(maxWidth: .infinity)
                }
            }
            .navigationTitle(entry.needsDiscovery ? "探してみよう" : "ことばの詳細").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } } }
            .sheet(item: $pickerSource) { source in
                ImagePicker(sourceType: source.uiSource, image: $pickedImage) { success in
                    pickerSource = nil
                    if success, let pickedImage { assess(pickedImage, sourceID: nil) }
                }
            }
            .onDisappear { assessmentTask?.cancel() }
        }.tint(SnaptaTheme.indigo)
    }
    private func assess(_ image: UIImage, sourceID: UUID?, sourceTitle: String? = nil) {
        assessmentTask?.cancel(); pendingImage = image; pendingSourceID = sourceID; pendingImageTitle = sourceTitle; pendingData = nil; assessment = nil; assessing = true
        let word = entry.dictionaryEntry
        assessmentTask = Task {
            defer { if !Task.isCancelled { assessing = false } }
            guard let data = await PhotoPreparation.shared.jpegData(image), !Task.isCancelled else { return }
            pendingData = data; pendingImage = UIImage(data: data)
            guard let word else { return }
            do {
                let result = try await KarutaGenerationService.shared.assessPhoto(data, for: word)
                guard !Task.isCancelled else { return }; assessment = result
            } catch { if !Task.isCancelled { assessment = nil } }
        }
    }
    private func confirmPhoto() {
        guard let pendingData else { return }
        entry.imageData = pendingData
        entry.imageTitle = pendingImageTitle ?? "自分で撮影・選択した画像"
        var record = assessment?.record ?? CardImageAssessment(method: "ユーザー確認", decision: "userSelected", userConfirmed: true)
        record.userConfirmed = true; record.sourceCardID = pendingSourceID; entry.imageAssessment = record
        entry.discoveredAt = pendingSourceID == nil ? .now : nil; entry.learnedAt = .now; entry.publicationConsentAt = nil
        feedback = "写真を追加しました。内容を確認して保存してください。"
        self.pendingImage = nil
    }
}
