import SwiftUI

/// Firewords: the family's daily five-letter word. Everyone in the round gets the same word,
/// six guesses, and three minutes on their own clock.
enum FirewordsGame {
    static let info = GameInfo(
        id: .firewords,
        title: "Firewords",
        tagline: "Crack today's five letters.",
        symbol: "textformat.abc",
        tint: HF.Palette.firewords,
        turnSeconds: 180
    )

    static let wordLength = 5
    static let maxGuesses = 6

    /// Same round seed → same word on every phone.
    /// Plain modulo on the generator's raw output (not `randomElement(using:)`), so the pick
    /// never depends on which iOS version's standard library a phone is running.
    static func answer(seed: UInt64, words: FirewordsWords = .shared) -> String {
        let list = words.answers
        guard !list.isEmpty else { return "HEART" }
        var rng = SeededGenerator(seed: seed)
        let raw: UInt64 = rng.next()
        let index = Int(raw % UInt64(list.count))
        return list[index]
    }

    /// Solved: (7 − guesses used) × 100 + whole seconds left. Unsolved: 0.
    static func score(solved: Bool, guessesUsed: Int, remaining: TimeInterval) -> Int {
        guard solved else { return 0 }
        let left = remaining.isFinite ? min(max(remaining, 0), 3600) : 0
        let used = min(max(guessesUsed, 1), maxGuesses)
        return (7 - used) * 100 + Int(left)
    }
}
