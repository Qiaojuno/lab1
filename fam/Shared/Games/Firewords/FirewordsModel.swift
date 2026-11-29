import Foundation
import Observation

// MARK: - Marks and scoring

/// One tile's verdict. The raw values are the compact codes that travel in the bubble.
enum FirewordsMark: String, Codable, CaseIterable {
    case correct = "C"
    case present = "P"
    case absent = "A"

    /// Keyboard colouring keeps the best thing we know: green beats yellow beats grey.
    var rank: Int {
        switch self {
        case .correct: return 3
        case .present: return 2
        case .absent: return 1
        }
    }

    /// VoiceOver wording.
    var spoken: String {
        switch self {
        case .correct: return "correct"
        case .present: return "in the word, wrong spot"
        case .absent: return "not in the word"
        }
    }
}

enum FirewordsScorer {
    /// Two passes so duplicate letters are fair: exact matches claim their letters first,
    /// then "present" is handed out only from the answer letters still unclaimed.
    static func marks(guess: [Character], answer: [Character]) -> [FirewordsMark] {
        var result = Array(repeating: FirewordsMark.absent, count: guess.count)
        let n = min(guess.count, answer.count)
        var unclaimed: [Character: Int] = [:]
        for i in 0..<n {
            if guess[i] == answer[i] {
                result[i] = .correct
            } else {
                unclaimed[answer[i], default: 0] += 1
            }
        }
        for i in 0..<n where result[i] != .correct {
            let letter = guess[i]
            if let left = unclaimed[letter], left > 0 {
                result[i] = .present
                unclaimed[letter] = left - 1
            }
        }
        return result
    }
}

// MARK: - Entry (what travels in the bubble)

/// Colours only, never letters, so a bubble can't spoil the word for anyone.
/// Short keys keep it tiny: a full six-row board is about 70 bytes of JSON.
/// Everything here may come from another phone: read it through `rows`, `usedGuesses`
/// and `isSolved`, which clamp and repair whatever arrived.
struct FirewordsEntry: Codable, Equatable {
    var r: [String]   // one code per guess, e.g. "CPAAC"
    var s: Bool       // solved
    var g: Int        // guesses used

    private enum CodingKeys: String, CodingKey {
        case r, s, g
    }

    init(r: [String], s: Bool, g: Int) {
        self.r = r
        self.s = s
        self.g = g
    }

    init(rows: [[FirewordsMark]], solved: Bool) {
        let kept = Array(rows.prefix(FirewordsGame.maxGuesses))
        let codes = kept.map { row in
            row.prefix(FirewordsGame.wordLength).map { $0.rawValue }.joined()
        }
        self.init(r: codes, s: solved, g: kept.count)
    }

    /// Previews and tests: `FirewordsEntry(codes: ["AAPAA", "CCCCC"], solved: true)`.
    init(codes: [String], solved: Bool) {
        self.init(r: codes, s: solved, g: codes.count)
    }

    /// Missing or mistyped fields fall back to "no guesses, not solved" instead of
    /// dropping the person from the results.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        r = (try? c.decode([String].self, forKey: .r)) ?? []
        s = (try? c.decode(Bool.self, forKey: .s)) ?? false
        g = (try? c.decode(Int.self, forKey: .g)) ?? 0
    }

    /// At most six rows of exactly five marks; unknown characters read as absent.
    var rows: [[FirewordsMark]] {
        r.prefix(FirewordsGame.maxGuesses).map { (code: String) -> [FirewordsMark] in
            var row: [FirewordsMark] = code.prefix(FirewordsGame.wordLength).map { ch in
                FirewordsMark(rawValue: String(ch)) ?? .absent
            }
            while row.count < FirewordsGame.wordLength {
                row.append(.absent)
            }
            return row
        }
    }

    /// The rows we can draw are the truth; `g` is only a fallback.
    var usedGuesses: Int {
        let drawn = rows.count
        return drawn > 0 ? drawn : min(max(g, 0), FirewordsGame.maxGuesses)
    }

    /// A "solved" claim only counts if the last row really is all green.
    var isSolved: Bool {
        guard s, let last = rows.last else { return false }
        return last.allSatisfy { $0 == .correct }
    }
}

// MARK: - Timing

enum FirewordsTiming {
    /// Gap between neighbouring tiles starting their flip.
    static let flipStagger: Double = 0.26
    /// Each half of a flip (face down to edge-on, then edge-on to face up).
    static let flipHalf: Double = 0.16
    /// From pressing Enter until the last tile in the row has landed.
    static let rowReveal: Double = flipStagger * 4 + flipHalf * 2
    /// How long the "Lovely" toast sits before the results take over.
    static let celebrate: Double = 1.0

    static func nanos(_ seconds: Double) -> UInt64 {
        UInt64(max(0, seconds) * 1_000_000_000)
    }
}

// MARK: - In-progress guesses (this phone only, never sent)

/// Guesses so far, saved per round so closing and reopening mid-game restores the board
/// (the clock keeps running meanwhile, like Deep Cuts and Sketchy).
enum FirewordsProgressStore {
    static func key(roundID: String, userID: String) -> String {
        "hf.firewords.progress." + String(roundID.prefix(80)) + "." + String(userID.prefix(80))
    }

    static func load(roundID: String, userID: String) -> [String] {
        let saved = UserDefaults.standard.stringArray(forKey: key(roundID: roundID, userID: userID)) ?? []
        return Array(saved.prefix(FirewordsGame.maxGuesses))
    }

    static func save(_ guesses: [String], roundID: String, userID: String) {
        UserDefaults.standard.set(Array(guesses.prefix(FirewordsGame.maxGuesses)),
                                  forKey: key(roundID: roundID, userID: userID))
    }

    static func clear(roundID: String, userID: String) {
        UserDefaults.standard.removeObject(forKey: key(roundID: roundID, userID: userID))
    }
}

// MARK: - Board (local play state, never sent)

enum FirewordsOutcome {
    case ignored, rejected, scored, solved, failed
}

@Observable
@MainActor
final class FirewordsBoard {
    let answer: [Character]
    private(set) var guesses: [[Character]] = []
    private(set) var marks: [[FirewordsMark]] = []
    private(set) var current: [Character] = []
    /// Rows whose flip has finished. The keyboard only learns from these,
    /// so key colours never give away a tile before it turns over.
    private(set) var revealedRows: Int = 0
    private(set) var isRevealing: Bool = false
    private(set) var solved: Bool = false
    private(set) var isOver: Bool = false
    private(set) var shakes: Int = 0
    private(set) var celebrations: Int = 0
    private(set) var toast: String? = nil

    @ObservationIgnored private var toastToken: Int = 0
    @ObservationIgnored var didSubmit: Bool = false

    /// `saved` replays guesses from an earlier sitting (see `FirewordsProgressStore`), so
    /// reopening mid-game keeps the board instead of handing out fresh guesses.
    init(answer: String, saved: [String] = []) {
        self.answer = Array(answer.uppercased())
        for word in saved.prefix(FirewordsGame.maxGuesses) {
            let letters = Array(word.uppercased())
            guard !isOver, letters.count == FirewordsGame.wordLength else { continue }
            let rowMarks = FirewordsScorer.marks(guess: letters, answer: self.answer)
            guesses.append(letters)
            marks.append(rowMarks)
            if rowMarks.allSatisfy({ $0 == .correct }) {
                solved = true
                isOver = true
            } else if guesses.count >= FirewordsGame.maxGuesses {
                isOver = true
            }
        }
        revealedRows = guesses.count
    }

    var canType: Bool { !isOver && !isRevealing }
    var isRowFull: Bool { current.count == FirewordsGame.wordLength }
    var guessWords: [String] { guesses.map { String($0) } }
    var answerText: String { String(answer) }

    var entry: FirewordsEntry {
        FirewordsEntry(rows: marks, solved: solved)
    }

    /// Best-known state per letter, from rows that have finished flipping.
    var keyStates: [Character: FirewordsMark] {
        var states: [Character: FirewordsMark] = [:]
        let count = min(revealedRows, guesses.count, marks.count)
        for rowIndex in 0..<count {
            let row = guesses[rowIndex]
            let rowMarks = marks[rowIndex]
            for i in 0..<min(row.count, rowMarks.count) {
                let letter = row[i]
                let mark = rowMarks[i]
                if let known = states[letter], known.rank >= mark.rank { continue }
                states[letter] = mark
            }
        }
        return states
    }

    // MARK: Input

    func add(_ letter: Character) {
        guard canType, current.count < FirewordsGame.wordLength else { return }
        current.append(letter)
    }

    func deleteLast() {
        guard canType, !current.isEmpty else { return }
        current.removeLast()
    }

    /// Scores the typed row. Returns what happened so the view can stop the clock and submit.
    func enter(words: FirewordsWords) -> FirewordsOutcome {
        guard canType else { return .ignored }
        guard isRowFull else {
            reject("Not enough letters")
            return .rejected
        }
        guard words.accepts(String(current)) else {
            reject("Not in word list")
            return .rejected
        }

        let rowMarks = FirewordsScorer.marks(guess: current, answer: answer)
        guesses.append(current)
        marks.append(rowMarks)
        current = []

        let won = rowMarks.allSatisfy { $0 == .correct }
        if won {
            solved = true
            isOver = true
        } else if guesses.count >= FirewordsGame.maxGuesses {
            isOver = true
        }

        isRevealing = true
        let landedRows = guesses.count
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: FirewordsTiming.nanos(FirewordsTiming.rowReveal))
            guard let self else { return }
            self.revealedRows = max(self.revealedRows, landedRows)
            self.isRevealing = false
            if won { self.celebrations += 1 }
        }

        if won { return .solved }
        return isOver ? .failed : .scored
    }

    /// The clock ran out: no more guesses.
    func expire() {
        isOver = true
        current = []
    }

    func showToast(_ message: String, seconds: Double = 1.4) {
        toastToken += 1
        let token = toastToken
        toast = message
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: FirewordsTiming.nanos(seconds))
            guard let self, self.toastToken == token else { return }
            self.toast = nil
        }
    }

    private func reject(_ message: String) {
        shakes += 1
        showToast(message)
    }
}

// MARK: - VoiceOver

enum FirewordsSpeech {
    static func row(_ index: Int, letters: [Character], marks: [FirewordsMark]) -> String {
        var parts: [String] = []
        for i in 0..<min(letters.count, marks.count) {
            parts.append("\(letters[i]), \(marks[i].spoken)")
        }
        return "Guess \(index + 1): " + parts.joined(separator: "; ")
    }

    static func colours(_ rows: [[FirewordsMark]]) -> String {
        guard !rows.isEmpty else { return "No guesses" }
        var parts: [String] = []
        for (index, row) in rows.enumerated() {
            let green = row.filter { $0 == .correct }.count
            let yellow = row.filter { $0 == .present }.count
            parts.append("Guess \(index + 1): \(green) green, \(yellow) yellow")
        }
        return parts.joined(separator: ". ")
    }
}
