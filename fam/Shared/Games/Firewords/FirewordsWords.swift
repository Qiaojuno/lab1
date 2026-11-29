import Foundation

/// The word lists, loaded once from FirewordsWords.json in the app bundle.
/// `answers` keeps the file's order: that order is how every phone agrees on the word,
/// so it is never sorted, shuffled or passed through a Set.
struct FirewordsWords {
    /// Uppercase, file order.
    let answers: [String]
    /// Answers ∪ extra allowed guesses, uppercase.
    private let valid: Set<String>
    /// False only when the bundled list failed to load: then any five letters are accepted,
    /// so a packaging problem never makes the game unplayable.
    private let strict: Bool

    static let shared: FirewordsWords = FirewordsWords.load()

    init(answers: [String], allowed: [String], strict: Bool = true) {
        self.answers = answers
        self.valid = Set(answers).union(allowed)
        self.strict = strict
    }

    /// `word` must already be uppercase.
    func accepts(_ word: String) -> Bool {
        guard word.count == FirewordsGame.wordLength else { return false }
        return strict ? valid.contains(word) : true
    }

    // MARK: Loading

    private struct File: Decodable {
        let answers: [String]
        let allowed: [String]
    }

    static func load(bundle: Bundle = .main) -> FirewordsWords {
        if let url = bundle.url(forResource: "FirewordsWords", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let file = try? JSONDecoder().decode(File.self, from: data) {
            let answers = clean(file.answers)
            if !answers.isEmpty {
                return FirewordsWords(answers: answers, allowed: clean(file.allowed))
            }
        }
        return FirewordsWords(answers: clean(fallbackAnswers), allowed: [], strict: false)
    }

    /// Uppercase A–Z, exactly five letters, first occurrence kept, order preserved.
    private static func clean(_ words: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        out.reserveCapacity(words.count)
        for raw in words {
            let word = raw.uppercased()
            guard word.count == FirewordsGame.wordLength,
                  word.allSatisfy({ $0 >= "A" && $0 <= "Z" }) else { continue }
            if seen.insert(word).inserted {
                out.append(word)
            }
        }
        return out
    }

    /// Used only if the JSON can't be read.
    private static let fallbackAnswers: [String] = [
        "apple", "beach", "bread", "candy", "chair", "cloud", "dance", "dream", "eagle", "flame",
        "grape", "heart", "honey", "horse", "house", "lemon", "light", "magic", "maple", "music",
        "ocean", "olive", "paint", "peach", "piano", "pizza", "plant", "quilt", "river", "robin",
        "salad", "smile", "spoon", "storm", "sugar", "sweet", "table", "tiger", "toast", "water",
        "whale", "world",
    ]
}
