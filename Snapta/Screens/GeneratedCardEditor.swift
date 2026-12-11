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
                        PaperPanel {
                            VStack(alignment: .leading, spacing: 12) {
                                WordMeaningContent(entry: entry, showsHeading: false, showsImage: false, showsDictionary: false)
                                if entry.dictionaryEntry?.meaningIsVerified != true {
                                    Text("意味・出典は未確認").font(.caption).foregroundStyle(SnaptaTheme.vermilion)
                                }
                                if entry.dictionaryEntry?.releaseApproved == false { Text("まだ公開できません").font(.caption) }
                                if entry.needsDiscovery {
                                    DisclosureGroup("ヒント") {
                                        Text(entry.dictionaryEntry?.photographable == false ? "意味を表すイラストや写真でも大丈夫。" : entry.discoveryHintText).font(.body).padding(.vertical, 8)
                                    }.frame(minHeight: 44)
                                }
                                DictionaryInfoView(entry: entry)
                            }
                        }
                        if let pendingImage {
                            PaperPanel {
                                VStack(spacing: 12) {
                                    Image(uiImage: pendingImage).resizable().scaledToFit().frame(maxHeight: 220)
                                    if assessing { ProgressView("確認中…"); Button("中止") { assessmentTask?.cancel(); self.pendingImage = nil; assessing = false }.frame(minHeight: 44) }
                                    else {
                                        Text(UICopy.photoAssessment(assessment)).font(.subheadline)
                                        PrimaryButton("使う", icon: "checkmark") { confirmPhoto() }.disabled(pendingData == nil)
                                        Button("選び直す") { self.pendingImage = nil; pickerSource = .library }.frame(minHeight: 44)
                                        Button("戻る") { self.pendingImage = nil }.frame(minHeight: 44)
                                    }
                                }
                            }
                        }
                        if !imageCandidates.isEmpty && pendingImage == nil {
                            PaperPanel {
                                VStack(alignment: .leading, spacing: 12) {
                                    Image(systemName: "photo.on.rectangle").accessibilityLabel("写真の候補")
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
                            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("撮る", systemImage: "camera") { pickerSource = .camera } }
                            Button("写真・イラスト", systemImage: "photo") { pickerSource = .library }
                        } label: { Label("写真", systemImage: "camera").accessibilityLabel(entry.imageData == nil ? "写真を追加" : "写真を変更").frame(minHeight: 44) }
                        Text("写真は自分だけに保存").font(.caption).foregroundStyle(SnaptaTheme.ink.opacity(0.6))
                        DisclosureGroup {
                            VStack(spacing: 12) {
                                TextField("ことば", text: $entry.word).textFieldStyle(.roundedBorder)
                                TextField("読み", text: $entry.reading).textFieldStyle(.roundedBorder)
                                TextField("意味", text: Binding(get: { entry.meaningText }, set: { entry.meaning = $0 }), axis: .vertical).textFieldStyle(.roundedBorder)
                                TextField("メモ", text: Binding(get: { entry.note ?? "" }, set: { entry.note = $0 }), axis: .vertical).textFieldStyle(.roundedBorder)
                            }.padding(.vertical, 12)
                        } label: { Image(systemName: "pencil").frame(minHeight: 44).accessibilityLabel("編集") }
                        if saveError { Text("保存できません。再試行してください。").foregroundStyle(SnaptaTheme.vermilion) }
                        PrimaryButton("保存", icon: "checkmark") {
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
            .navigationTitle(entry.needsDiscovery ? "探してみよう" : "詳細").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { IconAction("閉じる", systemImage: "xmark") { dismiss() } } }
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
        feedback = "写真を追加しました。確認して保存してください。"
        self.pendingImage = nil
    }
}

#if DEBUG
extension GeneratedCardEditor {
    static func copyReview(entry: KarutaEntry, photo: UIImage?) -> Self {
        var view = Self(entry: entry, save: { _ in true })
        view._pendingImage = State(initialValue: photo)
        view._pendingData = State(initialValue: photo?.pngData())
        return view
    }
}
#endif
