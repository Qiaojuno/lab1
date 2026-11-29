import Foundation

/// One accepted answer. Tiers are editorial estimates of how often people say it
/// (1 = most common, 6 = rarest) — not measured data.
struct DeepCutsAnswer: Hashable, Sendable {
    let text: String        // canonical, shown to everyone
    let aliases: [String]   // also accepted, never shown
    let tier: Int
}

struct DeepCutsQuestion: Identifiable, Hashable, Sendable {
    let id: String
    let prompt: String
    let answers: [DeepCutsAnswer]
    /// Normalized trailing words a guess may add or leave off ("cheese", "tree", "blue").
    let drop: [String]
}

// MARK: - Bundle format (DeepCutsQuestions.json)

/// `tiers[0]` holds tier-1 answers … `tiers[5]` tier-6. Each entry is "Canonical|alias|alias".
private struct DeepCutsRawQuestion: Decodable {
    let id: String
    let prompt: String
    let tiers: [[String]]
    let drop: [String]?

    func validated() -> DeepCutsQuestion? {
        let cleanID = String(self.id.trimmingCharacters(in: .whitespacesAndNewlines).prefix(DeepCutsEntry.maxQuestionIDLength))
        let cleanPrompt = self.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanID.isEmpty, !cleanPrompt.isEmpty else { return nil }

        var answers: [DeepCutsAnswer] = []
        for (offset, group) in tiers.prefix(DeepCutsGame.maxTier).enumerated() {
            for entry in group {
                let names = entry.split(separator: "|")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                guard let canonical = names.first else { continue }
                answers.append(DeepCutsAnswer(
                    text: String(canonical.prefix(DeepCutsGame.maxAnswerLength)),
                    aliases: Array(names.dropFirst()),
                    tier: offset + 1
                ))
            }
        }
        guard !answers.isEmpty else { return nil }

        let dropWords = (self.drop ?? [])
            .map { AnswerNormalizer.normalize($0) }
            .filter { !$0.isEmpty }
        return DeepCutsQuestion(id: cleanID, prompt: cleanPrompt, answers: answers, drop: dropWords)
    }
}

private struct DeepCutsRawFile: Decodable {
    let questions: [DeepCutsRawQuestion]
}

// MARK: - Bank

enum DeepCutsBank {
    /// Every question this phone knows, loaded once from the bundle (or the small fallback).
    static let all: [DeepCutsQuestion] = load()

    static func load() -> [DeepCutsQuestion] {
        if let url = Bundle.main.url(forResource: "DeepCutsQuestions", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let file = try? JSONDecoder().decode(DeepCutsRawFile.self, from: data) {
            let questions = uniqueByID(file.questions.compactMap { $0.validated() })
            if questions.count >= DeepCutsGame.questionsPerRound {
                return questions
            }
        }
        return uniqueByID(fallback.compactMap { $0.validated() })
    }

    /// The round's questions: same seed → same questions, in the same order, on every phone.
    /// Uses `next() % count` directly rather than `random(in:using:)`, whose algorithm
    /// belongs to the OS's Swift runtime and could differ between iOS versions.
    static func pick(seed: UInt64, count: Int = DeepCutsGame.questionsPerRound) -> [DeepCutsQuestion] {
        var rng = SeededGenerator(seed: seed)
        var pool = DeepCutsBank.all
        var picked: [DeepCutsQuestion] = []
        let target = min(max(count, 0), pool.count)
        while picked.count < target, !pool.isEmpty {
            let index = Int(rng.next() % UInt64(pool.count))
            picked.append(pool.remove(at: index))
        }
        return picked
    }

    static func question(id: String) -> DeepCutsQuestion? {
        all.first { $0.id == id }
    }

    /// Matches a typed answer against the question's answers, then aliases.
    static func judge(_ raw: String, for question: DeepCutsQuestion, timedOut: Bool = false) -> DeepCutsJudgement {
        let typed = DeepCutsText.clamp(raw, to: DeepCutsGame.maxAnswerLength)
        let guess = AnswerNormalizer.normalize(typed)
        guard !guess.isEmpty else {
            return DeepCutsJudgement(answer: "", tier: 0, typed: typed, timedOut: timedOut)
        }
        for candidate in candidates(for: guess, drop: question.drop) {
            let byName = question.answers.first { AnswerNormalizer.matches(candidate, $0.text) }
            let byAlias = question.answers.first { answer in
                answer.aliases.contains { AnswerNormalizer.matches(candidate, $0) }
            }
            if let hit = byName ?? byAlias {
                return DeepCutsJudgement(answer: hit.text, tier: hit.tier, typed: typed, timedOut: timedOut)
            }
        }
        return DeepCutsJudgement(answer: "", tier: 0, typed: typed, timedOut: timedOut)
    }

    /// The guess as typed, then with a "drop" word removed or added ("cheddar cheese" ↔ "cheddar").
    private static func candidates(for guess: String, drop: [String]) -> [String] {
        var result = [guess]
        for word in drop {
            let suffix = " " + word
            if guess.hasSuffix(suffix), guess.count > suffix.count {
                result.append(String(guess.dropLast(suffix.count)))
            } else if guess != word {
                result.append(guess + suffix)
            }
        }
        return result
    }

    private static func uniqueByID(_ questions: [DeepCutsQuestion]) -> [DeepCutsQuestion] {
        var seen = Set<String>()
        return questions.filter { seen.insert($0.id).inserted }
    }

    // MARK: Fallback (used only if the JSON is missing or unreadable)

    private static func raw(_ id: String, _ prompt: String, _ tiers: [[String]]) -> DeepCutsRawQuestion {
        DeepCutsRawQuestion(id: id, prompt: prompt, tiers: tiers, drop: nil)
    }

    private static let fallback: [DeepCutsRawQuestion] = [
        raw("f01", "Name a fruit you’d put in a fruit salad", [
            ["Strawberry", "Banana", "Grape", "Apple"], ["Pineapple", "Watermelon", "Blueberry"],
            ["Mango|Mangoes", "Kiwi"], ["Raspberry", "Cherry"], ["Papaya", "Pomegranate"], ["Lychee", "Passion fruit"],
        ]),
        raw("f02", "Name a farm animal", [
            ["Cow", "Pig", "Chicken|Hen", "Horse"], ["Sheep|Lamb", "Goat", "Duck"], ["Turkey", "Donkey"],
            ["Llama", "Alpaca"], ["Mule"], ["Ox|Oxen", "Emu"],
        ]),
        raw("f03", "Name a creature that lives in the ocean", [
            ["Shark", "Whale", "Dolphin"], ["Octopus|Octopi", "Jellyfish", "Starfish"], ["Seal", "Stingray|Ray"],
            ["Squid", "Seahorse", "Orca|Killer whale"], ["Narwhal", "Walrus"], ["Nautilus", "Sea cucumber"],
        ]),
        raw("f04", "Name a musical instrument", [
            ["Piano", "Guitar", "Drums"], ["Violin|Fiddle", "Flute", "Trumpet"], ["Clarinet", "Cello", "Harp"],
            ["Tuba", "Banjo"], ["Oboe", "Bagpipes"], ["Bassoon", "Triangle"],
        ]),
        raw("f05", "Name a kind of weather", [
            ["Rain", "Snow", "Sunny|Sun"], ["Cloudy|Clouds", "Thunderstorm|Storm", "Fog"], ["Sleet", "Tornado|Tornadoes"],
            ["Heat wave|Heatwave", "Frost"], ["Drought", "Monsoon"], ["Graupel", "Squall"],
        ]),
        raw("f06", "Name a board game", [
            ["Monopoly", "Chess", "Scrabble"], ["Clue|Cluedo", "Snakes and Ladders|Chutes and Ladders"],
            ["Risk", "Battleship"], ["Backgammon", "Operation"], ["Stratego", "Othello"], ["Go", "Mahjong"],
        ]),
        raw("f07", "Name a sport played with a ball", [
            ["Soccer", "Football", "Basketball", "Baseball"], ["Tennis", "Volleyball", "Golf"], ["Rugby", "Cricket"],
            ["Lacrosse", "Water polo"], ["Croquet", "Polo"], ["Jai alai", "Hurling"],
        ]),
        raw("f08", "Name a piece of furniture", [
            ["Couch|Sofa", "Chair", "Table", "Bed"], ["Dresser", "Desk"], ["Nightstand", "Recliner|Armchair"],
            ["Wardrobe", "Bench"], ["Futon", "Rocking chair"], ["Hammock", "Chesterfield|Davenport"],
        ]),
    ]
}
