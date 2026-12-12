import SwiftUI

struct KarutaReactionRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let entryID: UUID
    let word: String
    let reactionTime: TimeInterval
    let answeredAt: Date

    init(entry: KarutaEntry, reactionTime: TimeInterval, answeredAt: Date = .now) {
        id = UUID()
        entryID = entry.id
        word = entry.word
        self.reactionTime = reactionTime
        self.answeredAt = answeredAt
    }
}

enum ReactionSpeed: String {
    case flash = "一閃"
    case fast = "速い"
    case steady = "いい調子"
    case growing = "もう少し"
}

enum ReactionSpeedEvaluator {
    static func evaluate(_ seconds: TimeInterval) -> ReactionSpeed {
        switch seconds {
        case ..<1: .flash
        case ..<2: .fast
        case ..<3: .steady
        default: .growing
        }
    }
}

@MainActor
final class ReactionTimeTracker {
    private(set) var questionStartTime: ContinuousClock.Instant?
    private(set) var correctCardTouchTime: ContinuousClock.Instant?

    func questionDidFinishSpeaking() {
        questionStartTime = .now
        correctCardTouchTime = nil
    }

    func touchCorrectCard() -> TimeInterval? {
        guard correctCardTouchTime == nil, let start = questionStartTime else { return nil }
        let now = ContinuousClock.now
        correctCardTouchTime = now
        return Double(start.duration(to: now).components.attoseconds) / 1e18
            + Double(start.duration(to: now).components.seconds)
    }
}

struct KarutaGameResult {
    let answers: [KarutaReactionRecord]
    let attempts: Int
    let bestStreak: Int

    var correctCount: Int { answers.count }
    var accuracy: Double { attempts == 0 ? 0 : Double(correctCount) / Double(attempts) }
    var average: TimeInterval { answers.isEmpty ? 0 : answers.map(\.reactionTime).reduce(0, +) / Double(answers.count) }
    var best: KarutaReactionRecord? { answers.min(by: { $0.reactionTime < $1.reactionTime }) }
    var slowest: KarutaReactionRecord? { answers.max(by: { $0.reactionTime < $1.reactionTime }) }
}

@MainActor
final class KarutaGameViewModel: ObservableObject {
    enum Phase { case listening, playing, transitioning, finished }

    static let minimumCardCount = 2
    static let roundLimit = 4

    let cards: [KarutaEntry]
    @Published private(set) var clearedCardIDs: Set<UUID> = []
    @Published private(set) var currentEntry: KarutaEntry
    @Published private(set) var phase: Phase = .listening
    @Published private(set) var records: [KarutaReactionRecord] = []
    @Published private(set) var attempts = 0
    @Published private(set) var bestStreak = 0
    @Published private(set) var contactCardID: UUID?

    var responseRecorded: ((KarutaEntry, Bool) -> Void)?
    private let tracker = ReactionTimeTracker()
    private var streak = 0
    private var pendingReaction: TimeInterval?
    private let historyKey = "snapta.karuta.reactions.v1"

    init(entries: [KarutaEntry], initialID: UUID) {
        var seen = Set<UUID>()
        let unique = entries.filter { seen.insert($0.id).inserted }
        let playable = unique.isEmpty ? [LearningFlow.starterEntries[0]] : unique
        let first = playable.first(where: { $0.id == initialID }) ?? playable[0]
        let otherCards = playable.filter { $0.id != first.id }.shuffled()
        cards = ([first] + otherCards.prefix(Self.roundLimit - 1)).shuffled()
        currentEntry = first
    }

    var result: KarutaGameResult { .init(answers: records, attempts: attempts, bestStreak: bestStreak) }
    var acceptsInput: Bool { phase == .playing }

    func questionDidFinishSpeaking() {
        guard phase == .listening else { return }
        tracker.questionDidFinishSpeaking()
        phase = .playing
    }

    func cardTouched(_ entry: KarutaEntry) {
        guard acceptsInput else { return }
        contactCardID = entry.id
        if entry.id == currentEntry.id, pendingReaction == nil {
            pendingReaction = tracker.touchCorrectCard()
        }
    }

    func submit(_ entry: KarutaEntry) -> Bool? {
        guard acceptsInput else { return nil }
        attempts += 1
        responseRecorded?(currentEntry, entry.id == currentEntry.id)
        contactCardID = nil
        guard entry.id == currentEntry.id else {
            streak = 0
            return false
        }
        phase = .transitioning
        streak += 1
        bestStreak = max(bestStreak, streak)
        let reaction = pendingReaction ?? tracker.touchCorrectCard() ?? 0
        let record = KarutaReactionRecord(entry: entry, reactionTime: max(0, reaction))
        records.append(record)
        persist(record)
        return true
    }

    func advanceAfterCorrectCard() {
        guard phase == .transitioning else { return }
        clearedCardIDs.insert(currentEntry.id)
        guard let next = cards.first(where: { !clearedCardIDs.contains($0.id) }) else {
            phase = .finished
            return
        }
        currentEntry = next
        pendingReaction = nil
        phase = .listening
    }

    private func persist(_ record: KarutaReactionRecord) {
        var history = (UserDefaults.standard.data(forKey: historyKey))
            .flatMap { try? JSONDecoder().decode([KarutaReactionRecord].self, from: $0) } ?? []
        history.append(record)
        if let data = try? JSONEncoder().encode(Array(history.suffix(500))) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }
}

struct KarutaBoardLayout {
    static let minimumCardHeight: CGFloat = 140
    static let spacing: CGFloat = 12

    let cardSize: CGSize
    let centers: [CGPoint]

    init(count: Int, size: CGSize) {
        guard count > 0 else { cardSize = .zero; centers = []; return }
        let size = LayoutMetrics.size(size)
        let columns = min(count, 2)
        let rows = (count + 1) / 2
        let availableWidth = size.width - Self.spacing * CGFloat(columns + 1)
        let availableHeight = size.height - Self.spacing * CGFloat(rows + 1)
        let width = max(1, min(144, availableWidth / CGFloat(columns)))
        let height = max(1, min(width / 0.72, availableHeight / CGFloat(rows)))
        let cardSize = CGSize(width: min(width, height * 0.72), height: height)
        self.cardSize = cardSize

        let boardHeight = height * CGFloat(rows) + Self.spacing * CGFloat(rows - 1)
        centers = (0..<count).map { index in
            let row = index / 2
            let column = index % 2
            let rowCount = min(columns, count - row * 2)
            let stride = cardSize.width + Self.spacing
            let x = size.width / 2 + (CGFloat(column) - CGFloat(rowCount - 1) / 2) * stride
            let y = (size.height - boardHeight + height) / 2 + CGFloat(row) * (height + Self.spacing)
            return CGPoint(x: x, y: y)
        }
    }

    static func minimumHeight(for count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        let rows = CGFloat((count + 1) / 2)
        return minimumCardHeight * rows + spacing * (rows + 1)
    }
}
