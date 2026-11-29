import CryptoKit
import Foundation
import SwiftUI

// MARK: - Game info

/// Sketchy: async Pictionary for the family chat.
/// The first person to open today's round draws a secret word for 60 seconds. Everyone else
/// watches the drawing play back, then gets 30 seconds and three guesses.
enum SketchyGame {
    static let info = GameInfo(
        id: .sketchy,
        title: "Sketchy",
        tagline: "One draws. Everyone guesses.",
        symbol: "scribble.variable",
        tint: HF.Palette.sketchy,
        turnSeconds: 60
    )

    static let drawSeconds: TimeInterval = 60
    static let guessSeconds: TimeInterval = 30
    static let maxGuesses = 3
    static let maxGuessCharacters = 24
    static let maxGuessBytes = 48
    static let pointsPerCorrectGuess = 50
    static let maxGuessScore = 100 + 3 * 30

    /// A correct guess scores 100 plus 3 for every whole second left. A miss scores 0.
    static func guessScore(solved: Bool, secondsLeft: Int) -> Int {
        guard solved else { return 0 }
        return 100 + 3 * min(max(secondsLeft, 0), Int(guessSeconds))
    }

    /// `AnswerNormalizer.matches`, plus spacing doesn't matter: "hotdog" and "hot-dog" count
    /// for "hot dog", "lightbulb" for "light bulb".
    static func isCorrect(_ guess: String, word: String) -> Bool {
        if AnswerNormalizer.matches(guess, word) { return true }
        let squashedGuess = AnswerNormalizer.normalize(guess).replacingOccurrences(of: " ", with: "")
        let squashedWord = AnswerNormalizer.normalize(word).replacingOccurrences(of: " ", with: "")
        guard !squashedGuess.isEmpty else { return false }
        return squashedGuess == squashedWord
            || AnswerNormalizer.singular(squashedGuess) == AnswerNormalizer.singular(squashedWord)
    }
}

// MARK: - Wire types (travel inside the iMessage URL)

/// The drawer's setup, stored in `RoundState.hostData`.
struct SketchySetup: Codable, Equatable {
    static let version = 1

    var v: Int          // format version
    var w: Data         // the word, sealed with ChaChaPoly (see SketchySecret)
    var n: [Int]        // letters per word, for the blanks: "ice cream" -> [3, 5]
    var d: Data         // the drawing, packed by SketchyCodec (zlib, <= 6,000 bytes)

    /// Blanks layout from another phone, or nil if it doesn't make sense.
    static func validParts(_ parts: [Int]) -> [Int]? {
        guard (1...3).contains(parts.count),
              parts.allSatisfy({ (1...20).contains($0) }) else { return nil }
        return parts
    }
}

/// One player's entry. Compact keys keep it well under 200 bytes:
/// drawer `{"r":"d"}`, guesser `{"r":"g","s":true,"t":7,"w":["barn"]}`.
struct SketchyEntry: Codable, Equatable {
    enum Role: String {
        case drawer = "d"
        case guesser = "g"
    }

    var role: Role
    var solved: Bool
    var seconds: Int        // whole seconds the guesser used
    var wrong: [String]     // up to 3 wrong guesses, kept for the reveal

    init(role: Role, solved: Bool = false, seconds: Int = 0, wrong: [String] = []) {
        self.role = role
        self.solved = role == .guesser && solved
        self.seconds = min(max(seconds, 0), Int(SketchyGame.guessSeconds))
        self.wrong = role == .guesser ? SketchyEntry.clean(wrong) : []
    }

    static let drawer = SketchyEntry(role: .drawer)

    static func guesser(solved: Bool, seconds: Int, wrong: [String]) -> SketchyEntry {
        SketchyEntry(role: .guesser, solved: solved, seconds: seconds, wrong: wrong)
    }

    /// One line, trimmed, at most 24 characters and 48 UTF-8 bytes.
    static func cleanGuess(_ raw: String) -> String {
        let oneLine = raw.components(separatedBy: .newlines).joined(separator: " ")
        let trimmed = oneLine.trimmingCharacters(in: .whitespacesAndNewlines)
        var out = ""
        for character in trimmed.prefix(SketchyGame.maxGuessCharacters) {
            if out.utf8.count + character.utf8.count > SketchyGame.maxGuessBytes { break }
            out.append(character)
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    static func clean(_ guesses: [String]) -> [String] {
        var out: [String] = []
        for raw in guesses.prefix(SketchyGame.maxGuesses) {
            let guess = cleanGuess(raw)
            if !guess.isEmpty { out.append(guess) }
        }
        return out
    }

    private enum CodingKeys: String, CodingKey {
        case role = "r"
        case solved = "s"
        case seconds = "t"
        case wrong = "w"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decode(String.self, forKey: .role)
        guard let role = Role(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(forKey: .role, in: container, debugDescription: "Unknown role")
        }
        let solved = (try? container.decodeIfPresent(Bool.self, forKey: .solved)) ?? false
        let seconds = (try? container.decodeIfPresent(Int.self, forKey: .seconds)) ?? 0
        let wrong = (try? container.decodeIfPresent([String].self, forKey: .wrong)) ?? []
        self.init(role: role, solved: solved, seconds: seconds, wrong: wrong)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(role.rawValue, forKey: .role)
        guard role == .guesser else { return }
        try container.encode(solved, forKey: .solved)
        try container.encode(seconds, forKey: .seconds)
        if !wrong.isEmpty { try container.encode(wrong, forKey: .wrong) }
    }
}

// MARK: - Decoded round

/// Everything a phone needs from the drawer's setup, decoded and validated.
/// `nil` means the bubble was damaged or tampered with: show the "Couldn't load" state.
struct SketchyRound {
    let word: String            // only shown at reveal; used to check guesses
    let parts: [Int]
    let strokes: [SketchyStroke]

    static func load(from round: RoundState) -> SketchyRound? {
        guard let setup = round.hostSetup(SketchySetup.self),
              setup.v == SketchySetup.version,
              let word = SketchySecret.open(setup.w, roundID: round.roundID),
              let strokes = SketchyCodec.decode(setup.d) else { return nil }
        let parts = SketchySetup.validParts(setup.n) ?? SketchyWords.parts(of: word)
        guard !parts.isEmpty else { return nil }
        return SketchyRound(word: word, parts: parts, strokes: strokes)
    }
}

// MARK: - Per-phone keys

/// Timer and UserDefaults keys for this round on this phone.
struct SketchyKeys {
    let base: String

    init(roundID: String, playerID: String) {
        base = "\(roundID).\(playerID)"
    }

    // TurnTimer adds its own "hf.turn." prefix.
    var drawTimer: String { base + ".draw" }
    var guessTimer: String { base + ".guess" }

    var drawStarted: String { "sketchy.started." + base + ".draw" }
    var guessStarted: String { "sketchy.started." + base + ".guess" }
    var drawProgress: String { "sketchy.wip." + base }
    var wrongGuesses: String { "sketchy.wrong." + base }
}

// MARK: - Word list

/// ~200 family-friendly, drawable nouns from SketchyWords.json, with a small built-in fallback.
enum SketchyWords {
    static let all: [String] = load()

    static let fallback: [String] = [
        "cat", "house", "apple", "sun", "tree", "fish", "boat", "cake", "umbrella", "snowman",
        "rocket", "guitar", "pizza", "bicycle", "castle", "turtle", "lighthouse", "kite",
        "teapot", "rainbow", "penguin", "candle", "banana", "camping"
    ]

    /// Same round seed, same word on every phone with the same list. Plain modulo (not
    /// `randomElement(using:)`) so the pick can't change with a Swift standard-library update.
    static func word(using rng: inout SeededGenerator) -> String {
        let list = all
        guard !list.isEmpty else { return "house" }
        let index = Int(rng.next() % UInt64(list.count))
        return list[index]
    }

    static func parts(of word: String) -> [Int] {
        word.split(separator: " ").map { $0.count }
    }

    static func sanitize(_ raw: String) -> String? {
        let word = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard (2...20).contains(word.count),
              word.allSatisfy({ $0 == " " || ($0.isLetter && $0.isASCII) }),
              !word.contains("  "),
              (1...3).contains(parts(of: word).count) else { return nil }
        return word
    }

    private static func load() -> [String] {
        guard let url = Bundle.main.url(forResource: "SketchyWords", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String].self, from: data) else { return fallback }
        var seen = Set<String>()
        var words: [String] = []
        for raw in decoded {
            guard let word = sanitize(raw), seen.insert(word).inserted else { continue }
            words.append(word)
        }
        return words.count >= 20 ? words : fallback
    }
}

// MARK: - Sealed word

/// Keeps the word out of the raw URL. The key comes from the round ID, so this is
/// obfuscation against peeking at the bubble, not real secrecy.
enum SketchySecret {
    private static func key(for roundID: String) -> SymmetricKey {
        let digest = SHA256.hash(data: Data(("sketchy|" + roundID).utf8))
        return SymmetricKey(data: Data(digest))
    }

    static func seal(_ word: String, roundID: String) -> Data? {
        guard let box = try? ChaChaPoly.seal(Data(word.utf8), using: key(for: roundID)) else { return nil }
        return box.combined
    }

    static func open(_ sealed: Data, roundID: String) -> String? {
        // 12-byte nonce + ciphertext + 16-byte tag; words are short.
        guard sealed.count > 28, sealed.count <= 128,
              let box = try? ChaChaPoly.SealedBox(combined: sealed),
              let plain = try? ChaChaPoly.open(box, using: key(for: roundID)),
              let text = String(data: plain, encoding: .utf8) else { return nil }
        let word = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty, word.count <= 40 else { return nil }
        return word
    }
}
