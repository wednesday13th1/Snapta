import Foundation
#if !canImport(UIKit)
// No rendering in these macOS data tests. The production image codecs are tested in the simulator.
final class UIImage {
    let data: Data
    init?(data: Data) { self.data = data }
    func jpegData(compressionQuality: CGFloat) -> Data? { data }
}
#endif

@main struct LayoutAndStorageTests {
    @MainActor static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SnaptaStability-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "SnaptaStability-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let daily = DailyProgressManager(defaults: defaults)
        let card = KarutaEntry(word: "保存した言葉", reading: "ことば", imageTitle: "写真", symbol: "", isUserCreated: true, meaning: "元の意味")
        let url = root.appendingPathComponent("entries.json")
        try JSONEncoder().encode([card]).write(to: url)
        let flow = LearningFlow(dailyProgress: daily, storageURL: url, defaults: defaults)
        precondition(flow.currentEntry == card)
        precondition(flow.deleteRecord(id: card.id))
        precondition(flow.entries.isEmpty)
        precondition(!flow.currentEntry.word.isEmpty) // Empty collections still have a safe display fallback.
        precondition(flow.entries.isEmpty, "Fallback must not reinsert a deleted saved card")
        let emptied = try JSONDecoder().decode([KarutaEntry].self, from: Data(contentsOf: url)); precondition(emptied.isEmpty)

        let blocker = root.appendingPathComponent("blocked")
        try Data("original".utf8).write(to: blocker)
        let failure = LearningFlow(dailyProgress: daily, storageURL: blocker.appendingPathComponent("entries.json"), defaults: defaults)
        let original = failure.entries
        precondition(!failure.addWord(word: "追加", reading: "ついか", meaning: "意味", category: "分類"))
        precondition(failure.entries == original && failure.storageError != nil)
        let originalBytes = try Data(contentsOf: blocker); precondition(originalBytes == Data("original".utf8))
        try FileManager.default.removeItem(at: blocker)
        precondition(failure.addWord(word: "追加", reading: "ついか", meaning: "意味", category: "分類"))
        precondition(failure.storageError == nil && failure.entries.count == original.count + 1)
        let persisted = try JSONDecoder().decode([KarutaEntry].self, from: Data(contentsOf: blocker.appendingPathComponent("entries.json")))
        precondition(persisted == failure.entries)

        let broken = root.appendingPathComponent("broken.json")
        let bytes = Data("{broken data".utf8); try bytes.write(to: broken)
        let protected = LearningFlow(dailyProgress: daily, storageURL: broken, defaults: defaults)
        precondition(protected.storageError != nil)
        precondition(!protected.addWord(word: "上書きしない", reading: "", meaning: "", category: ""))
        let kept = try Data(contentsOf: broken); precondition(kept == bytes)

        let legacyURL = root.appendingPathComponent("legacy.json")
        let legacyData = try JSONEncoder().encode([card])
        defaults.set(legacyData, forKey: "snapta.karuta.entries.v1")
        let migrated = LearningFlow(dailyProgress: daily, storageURL: legacyURL, defaults: defaults)
        precondition(migrated.entries == [card] && defaults.data(forKey: "snapta.karuta.entries.v1") == nil)
        let migratedBytes = try Data(contentsOf: legacyURL); precondition(migratedBytes == legacyData)

        for size in [CGSize.zero, CGSize(width: -10, height: -100), CGSize(width: CGFloat.nan, height: CGFloat.infinity), CGSize(width: 320, height: 200), CGSize(width: 402, height: 874), CGSize(width: 1024, height: 1366)] {
            let safe = LayoutMetrics.size(size)
            precondition(safe.width.isFinite && safe.height.isFinite && safe.width >= 0 && safe.height >= 0)
            for count in 0...4 {
                let board = KarutaBoardLayout(count: count, size: size)
                precondition(board.cardSize.width.isFinite && board.cardSize.height.isFinite)
                precondition(board.centers.count == count)
                precondition(board.centers.allSatisfy { $0.x.isFinite && $0.y.isFinite })
            }
        }
        precondition(LayoutMetrics.patternGrid(size: CGSize(width: CGFloat.infinity, height: 1), radius: 25) == nil)
        precondition(LayoutMetrics.patternGrid(size: CGSize(width: 1, height: -100), radius: 25) == nil)
        let huge = LayoutMetrics.patternGrid(size: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude), radius: 25)!
        precondition(huge.rows.count < 520 && huge.columns.count < 520)
        let grid = LayoutMetrics.patternGrid(size: CGSize(width: 402, height: 874), radius: 25)!
        precondition(CGFloat(grid.rows.upperBound) * 18 >= 874 && CGFloat(grid.columns.upperBound) * 50 >= 402)
        print("Stability: empty deletion, failed-write rollback/retry, corrupt-file protection, legacy migration, finite layout and bounded background passed")
    }
}
