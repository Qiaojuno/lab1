import SwiftUI

/// Deep Cuts: name something in a category; the rarer your answer, the deeper you dive.
/// Everyone in the chat gets the same questions for the round (seeded from the round ID).
enum DeepCutsGame {
    static let info = GameInfo(
        id: .deepCuts,
        title: "Deep Cuts",
        tagline: "The rarer the answer, the deeper you dive.",
        symbol: "water.waves",
        tint: HF.Palette.deepCuts,
        turnSeconds: 20
    )

    /// Questions per daily round. 5 or 7 also fit the bubble budget (see `DeepCutsEntry`).
    static let questionsPerRound = 2

    /// Metres per rarity tier. Index = tier; tier 0 = "Not on our list".
    static let tierPoints: [Int] = [0, 10, 20, 40, 70, 110, 160]

    /// Family bonus for an accepted answer nobody else in the round gave.
    static let onlyYouBonus = 25

    static let maxTier = 6
    static let maxAnswerLength = 40

    static func points(forTier tier: Int) -> Int {
        guard tier >= 0, tier < tierPoints.count else { return 0 }
        return tierPoints[tier]
    }

    /// Deepest dive possible in a round without bonuses.
    static var maxBaseDepth: Int { questionsPerRound * points(forTier: maxTier) }

    /// Deepest dive possible in a round (every answer tier 6 and "Only you"). Scales the gauges.
    static var maxDepth: Int { questionsPerRound * (points(forTier: maxTier) + onlyYouBonus) }
}

// MARK: - Entry (travels inside the iMessage URL)

/// One player's finished dive. Short keys keep the bubble small:
/// `q` question IDs, `a` matched canonical answers ("" = not on our list), `t` tiers 0–6, `e` seconds used.
/// Typed text never leaves the phone — only canonical answers from our own list.
/// Size: ~110 bytes typical, ~330 bytes worst case for 5 questions (~450 for 7), before base64.
struct DeepCutsEntry: Codable, Equatable {
    var q: [String]
    var a: [String]
    var t: [Int]
    var e: Int

    enum CodingKeys: String, CodingKey {
        case q, a, t, e
    }

    /// Hard cap on questions read from another phone.
    static let maxQuestions = 10
    static let maxQuestionIDLength = 12

    var count: Int { min(q.count, a.count, t.count) }

    /// Index of the first answer for each distinct question (ignores duplicated IDs from bad data).
    var distinctIndices: [Int] {
        var seen = Set<String>()
        var result: [Int] = []
        for i in 0..<count where seen.insert(q[i]).inserted {
            result.append(i)
        }
        return result
    }

    var baseScore: Int {
        distinctIndices.reduce(0) { $0 + DeepCutsGame.points(forTier: t[$1]) }
    }

    func index(of questionID: String) -> Int? {
        distinctIndices.first { q[$0] == questionID }
    }
}

extension DeepCutsEntry {
    /// Lenient decoding: entries come from other phones, so anything odd becomes "no answer".
    /// Declared in an extension so the memberwise initializer stays available.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawQ: [String] = (try? container.decodeIfPresent([String].self, forKey: .q)) ?? []
        let rawA: [String] = (try? container.decodeIfPresent([String].self, forKey: .a)) ?? []
        let rawT: [Int] = (try? container.decodeIfPresent([Int].self, forKey: .t)) ?? []
        let rawE: Int = (try? container.decodeIfPresent(Int.self, forKey: .e)) ?? 0

        let n = min(rawQ.count, rawA.count, rawT.count, DeepCutsEntry.maxQuestions)
        var ids: [String] = []
        var answers: [String] = []
        var tiers: [Int] = []
        for i in 0..<n {
            var answer = DeepCutsText.clamp(rawA[i], to: DeepCutsGame.maxAnswerLength)
            var tier = min(max(rawT[i], 0), DeepCutsGame.maxTier)
            if answer.isEmpty || tier == 0 {
                answer = ""
                tier = 0
            }
            ids.append(DeepCutsText.clamp(rawQ[i], to: DeepCutsEntry.maxQuestionIDLength))
            answers.append(answer)
            tiers.append(tier)
        }
        self.init(q: ids, a: answers, t: tiers, e: min(max(rawE, 0), 3600))
    }
}

// MARK: - Judging

/// The result of one typed answer.
struct DeepCutsJudgement: Equatable {
    let answer: String      // canonical answer, "" when not on our list
    let tier: Int           // 0 when not on our list
    let typed: String       // what the player typed (stays on this phone)
    let timedOut: Bool

    var accepted: Bool { tier > 0 }
    var points: Int { DeepCutsGame.points(forTier: tier) }
}

// MARK: - Text hygiene

enum DeepCutsText {
    /// Strips control characters and newlines, trims, and caps the length (in characters).
    static func clamp(_ raw: String, to maxLength: Int) -> String {
        let kept = raw.unicodeScalars.filter { scalar in
            !CharacterSet.controlCharacters.contains(scalar) && !CharacterSet.newlines.contains(scalar)
        }
        let trimmed = String(kept).trimmingCharacters(in: .whitespaces)
        return String(trimmed.prefix(max(0, maxLength)))
    }

    /// A display name from another phone: cleaned, short, never empty.
    static func displayName(_ raw: String) -> String {
        let name = clamp(raw, to: 20)
        return name.isEmpty ? "Family member" : name
    }

    /// One character for a gauge marker.
    static func initial(of name: String) -> String {
        guard let first = name.first else { return "?" }
        return String(first).uppercased()
    }
}
