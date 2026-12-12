import Foundation

// The game only uses this fallback when given an empty input set.
enum LearningFlow {
    static let starterEntries = [KarutaEntry(word: "反射", category: "理科")]
}

@MainActor
func verifyKarutaRegression() {
    let cards = (0..<6).map { KarutaEntry(word: "言葉\($0)", category: "理科") }
    let game = KarutaGameViewModel(entries: cards, initialID: cards[2].id)
    precondition(game.cards.count == KarutaGameViewModel.roundLimit)
    precondition(Set(game.cards.map(\.id)).count == game.cards.count)
    precondition(game.currentEntry.id == cards[2].id)
    precondition(game.submit(game.currentEntry) == nil, "Answers before speech finishes must be rejected")
    game.questionDidFinishSpeaking()
    let wrong = game.cards.first { $0.id != game.currentEntry.id }!
    precondition(game.submit(wrong) == false)
    precondition(game.records.isEmpty && game.attempts == 1)
    for _ in 0..<game.cards.count {
        game.questionDidFinishSpeaking()
        let answer = game.currentEntry
        precondition(game.submit(answer) == true)
        precondition(game.submit(answer) == nil, "Double submits must not add points")
        game.advanceAfterCorrectCard()
    }
    precondition(game.phase == .finished)
    precondition(game.records.count == 4 && game.attempts == 5)
    precondition(game.result.accuracy == 0.8)
    precondition(game.clearedCardIDs.count == 4)
    let duplicated = KarutaGameViewModel(entries: cards + cards, initialID: cards[0].id)
    precondition(Set(duplicated.cards.map(\.id)).count == duplicated.cards.count, "Duplicate saved IDs must not enter the board")
    let single = KarutaGameViewModel(entries: [cards[0]], initialID: cards[0].id)
    single.questionDidFinishSpeaking()
    precondition(single.submit(cards[0]) == true)
    single.advanceAfterCorrectCard()
    precondition(single.phase == .finished)
    print("Karuta regression: round limit, input gating, wrong answers, double submits, results, single-card set passed")
}
