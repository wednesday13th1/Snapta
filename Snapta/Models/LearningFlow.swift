import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum LearningStep: Int, CaseIterable { case today, camera, saved, quiz, flashcards }

@MainActor
final class LearningFlow: ObservableObject {
    @Published var step: LearningStep = .today
    @Published var entries: [KarutaEntry]
    @Published var currentEntryID: UUID
    @Published var selectedAnswer: UUID?
    @Published var capturedImage: UIImage?
    @Published var quizMessage: String?
    @Published var quizCompleted = false
    @Published var storageError: String?
    private let fileURL: URL?
    private let defaults: UserDefaults
    private var persistedEntries: [KarutaEntry] = []
    private var writable = true

    let dailyProgress: DailyProgressManager

    private static let legacyStorageKey = "snapta.karuta.entries.v1"
    private static let storageFileName = "karuta-entries-v1.json"
    nonisolated static let starterEntries = [
        KarutaEntry(word: "反射", reading: "はんしゃ", imageTitle: "水たまり", symbol: "drop.fill", meaning: "光がものに当たって、はね返ること。", category: "理科", example: "鏡に光が当たると、光が反射する。", explanation: "鏡に顔が映るのも、光がはね返るからだよ。"),
        KarutaEntry(word: "蒸発", reading: "じょうはつ", imageTitle: "湯気", symbol: "cloud.fill", meaning: "液体が気体に変わること。", category: "理科", example: "ぬれた服の水が蒸発して、服がかわく。", explanation: "水は、目に見えない水じょう気になって空気にまざるよ。"),
        KarutaEntry(word: "対称", reading: "たいしょう", imageTitle: "ちょう", symbol: "butterfly.fill", meaning: "折ったとき、形がぴったり重なること。", category: "算数・数学", example: "このハートは、左右対称の形だ。", explanation: "左右対称の形は、真ん中で折ると両側がぴったり重なるよ。"),
        KarutaEntry(word: "循環", reading: "じゅんかん", imageTitle: "水のめぐり", symbol: "arrow.triangle.2.circlepath", meaning: "ひとめぐりして、また元へ戻ること。", category: "理科", example: "体の中を血液が循環している。", explanation: "同じ道すじを、ぐるぐるめぐることだよ。"),
        KarutaEntry(word: "摩擦", reading: "まさつ", imageTitle: "こする手", symbol: "hands.sparkles.fill", meaning: "ものの動きをさまたげる力。", category: "理科", example: "手をこすると、摩擦であたたかくなる。", explanation: "ものがふれ合うと、すべりにくくなるよ。"),
        KarutaEntry(word: "透明", reading: "とうめい", imageTitle: "ガラス", symbol: "square.on.square", meaning: "向こう側が透けて見えること。", category: "身の回り", example: "透明なコップの中に、水を入れる。", explanation: "ガラスのように、光を通して向こうのものが見えるよ。"),
        KarutaEntry(word: "重力", reading: "じゅうりょく", imageTitle: "落ちるりんご", symbol: "arrow.down", meaning: "ものを地面の方へ引っぱる力。", category: "理科", example: "ボールが重力で地面に落ちる。", explanation: "手をはなしたものが落ちるのは、地球に引っぱられるからだよ。")
    ]

    init(dailyProgress: DailyProgressManager, storageURL: URL? = nil, defaults: UserDefaults = .standard) {
        self.dailyProgress = dailyProgress
        let target = storageURL ?? Self.storageURL
        self.fileURL = target; self.defaults = defaults
        let initialEntries: [KarutaEntry]
        let loaded = Self.loadSavedEntries(at: target, defaults: defaults)
        if let saved = loaded, !saved.isEmpty {
            initialEntries = saved
        } else {
            initialEntries = Self.starterEntries
        }
        entries = initialEntries
        persistedEntries = initialEntries
        if let target, FileManager.default.fileExists(atPath: target.path), loaded == nil {
            writable = false
            storageError = "保存データを読み込めません。元のデータを保護するため保存を停止しています。"
        }
        let savedDailyWordID = dailyProgress.currentDailyWordID
        currentEntryID = initialEntries.first(where: { $0.id == savedDailyWordID && !$0.isLearned })?.id
            ?? initialEntries.first(where: { !$0.isLearned })?.id
            ?? initialEntries[0].id
        if initialEntries.contains(where: { $0.id == currentEntryID && !$0.isLearned }) {
            dailyProgress.setCurrentDailyWordID(currentEntryID)
        } else {
            dailyProgress.setCurrentDailyWordID(nil)
        }
    }

    var currentEntry: KarutaEntry { entries.first(where: { $0.id == currentEntryID }) ?? entries.first ?? Self.starterEntries[0] }
    var word: String { currentEntry.word }
    var learnedEntries: [KarutaEntry] { entries.filter(\.isLearned) }
    var hasUnregisteredWords: Bool { entries.contains(where: { !$0.isLearned }) }

    @discardableResult
    func selectNextUnregisteredWord() -> Bool {
        guard let next = entries.first(where: { !$0.isLearned && $0.id != currentEntryID })
                ?? entries.first(where: { !$0.isLearned }) else { return false }
        select(next)
        dailyProgress.setCurrentDailyWordID(next.id)
        return true
    }

    func refreshDailyWordForNewDay() {
        if !selectNextUnregisteredWord() {
            dailyProgress.setCurrentDailyWordID(nil)
        }
    }

    func select(_ entry: KarutaEntry) {
        currentEntryID = entry.id
        capturedImage = entry.image
    }

    @discardableResult
    func addWord(word: String, reading: String, meaning: String, category: String, explanation: String = "", example: String = "") -> Bool {
        let entry = KarutaEntry(
            word: word.trimmingCharacters(in: .whitespacesAndNewlines),
            reading: reading.trimmingCharacters(in: .whitespacesAndNewlines),
            imageTitle: "自分で見つけた写真", symbol: "viewfinder", isUserCreated: true,
            meaning: meaning.trimmingCharacters(in: .whitespacesAndNewlines), category: category, example: example, explanation: explanation
        )
        entries.append(entry)
        select(entry)
        return persist()
    }

    @discardableResult
    func addEntry(word: String, reading: String, imageTitle: String, meaning: String, image: UIImage, explanation: String = "", example: String = "") -> Bool {
        let entry = KarutaEntry(
            word: word.trimmingCharacters(in: .whitespacesAndNewlines),
            reading: reading.trimmingCharacters(in: .whitespacesAndNewlines),
            imageTitle: imageTitle.trimmingCharacters(in: .whitespacesAndNewlines), symbol: "photo.fill",
            imageData: image.jpegData(compressionQuality: 0.82), isUserCreated: true,
            meaning: meaning.trimmingCharacters(in: .whitespacesAndNewlines), category: "身の回り", learnedAt: Date(), example: example, explanation: explanation
        )
        entries.append(entry)
        select(entry)
        return persist()
    }

    @discardableResult
    func updateNote(_ note: String) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == currentEntryID }) else { return false }
        entries[index].note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return persist()
    }

    @discardableResult
    func updateEntry(id: UUID, word: String, reading: String, meaning: String, image: UIImage?) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        entries[index].word = word.trimmingCharacters(in: .whitespacesAndNewlines)
        entries[index].reading = reading.trimmingCharacters(in: .whitespacesAndNewlines)
        entries[index].meaning = meaning.trimmingCharacters(in: .whitespacesAndNewlines)
        if let image { entries[index].imageData = image.jpegData(compressionQuality: 0.82) }
        return persist()
    }

    @discardableResult
    func deleteRecord(id: UUID) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        if entries[index].isUserCreated {
            entries.remove(at: index)
        } else {
            entries[index].imageData = nil
            entries[index].learnedAt = nil
        }
        if !entries.contains(where: { $0.id == currentEntryID }), let first = entries.first {
            select(first)
        }
        return persist()
    }

    @discardableResult
    func saveCapturedImage() -> Bool {
        guard let capturedImage, let index = entries.firstIndex(where: { $0.id == currentEntryID }) else { return false }
        entries[index].imageData = capturedImage.jpegData(compressionQuality: 0.82)
        entries[index].learnedAt = Date()
        return persist()
    }

    /// Completes the home learning flow without creating a duplicate word entry.
    @discardableResult
    func registerCurrentWord(userMeaning: String, image: UIImage) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == currentEntryID }) else { return false }
        entries[index].meaning = userMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
        entries[index].imageData = image.jpegData(compressionQuality: 0.82)
        entries[index].learnedAt = Date()
        capturedImage = image
        guard persist() else { return false }
        dailyProgress.recordRegistration()
        if !selectNextUnregisteredWord() {
            dailyProgress.setCurrentDailyWordID(nil)
        }
        return true
    }

    func go(_ next: LearningStep) { withAnimation(.easeInOut(duration: 0.3)) { step = next } }
    func reset() {
        selectedAnswer = nil
        capturedImage = currentEntry.image
        quizMessage = nil
        quizCompleted = false
        go(.today)
    }
    func answer(_ entry: KarutaEntry) {
        selectedAnswer = entry.id
        quizCompleted = entry.id == currentEntryID
        quizMessage = quizCompleted ? "正解！ ことばと写真がそろったよ" : "もう一度考えてみよう"
    }
    func nextQuizWord() {
        let choices = learnedEntries
        guard !choices.isEmpty else { return }
        if let currentIndex = choices.firstIndex(where: { $0.id == currentEntryID }) {
            select(choices[(currentIndex + 1) % choices.count])
        } else if let first = choices.first {
            select(first)
        }
        selectedAnswer = nil
        quizMessage = nil
        quizCompleted = false
    }
    @discardableResult
    private func persist() -> Bool {
        guard writable, let storageURL = fileURL else {
            restorePersistedEntries()
            if storageError == nil { storageError = "保存先を利用できません。もう一度お試しください。" }
            return false
        }
        do {
            let data = try JSONEncoder().encode(entries)
            try FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: storageURL, options: .atomic)
            persistedEntries = entries
            defaults.removeObject(forKey: Self.legacyStorageKey)
            storageError = nil
            return true
        } catch {
            restorePersistedEntries()
            storageError = "保存できませんでした。空き容量などを確認して、もう一度お試しください。"
            return false
        }
    }

    private func restorePersistedEntries() {
        entries = persistedEntries
        if let entry = entries.first(where: { $0.id == currentEntryID }) ?? entries.first {
            currentEntryID = entry.id; capturedImage = entry.image
        } else { capturedImage = nil }
    }

    private static var storageURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Snapta", isDirectory: true)
            .appendingPathComponent(storageFileName, isDirectory: false)
    }

    private static func loadSavedEntries(at storageURL: URL?, defaults: UserDefaults) -> [KarutaEntry]? {
        if let storageURL, FileManager.default.fileExists(atPath: storageURL.path) {
            guard let data = try? Data(contentsOf: storageURL),
                  let saved = try? JSONDecoder().decode([KarutaEntry].self, from: data) else { return nil }
            return saved
        }

        guard let legacyData = defaults.data(forKey: legacyStorageKey),
              let saved = try? JSONDecoder().decode([KarutaEntry].self, from: legacyData) else {
            return nil
        }

        if let storageURL {
            do {
                try FileManager.default.createDirectory(
                    at: storageURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try legacyData.write(to: storageURL, options: .atomic)
                defaults.removeObject(forKey: legacyStorageKey)
            } catch {
                // Keep the legacy value so migration can be retried without losing data.
            }
        }
        return saved
    }
}
