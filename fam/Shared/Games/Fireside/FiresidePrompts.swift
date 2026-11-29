import Foundation

/// The five kinds of Fireside question (the team's research pack).
enum FiresideCategory: String, Codable, CaseIterable, Sendable {
    case growingUp, parentAsPerson, everyday, hypothetical, smallDisclosure

    /// Short label for the category pill on the prompt card.
    var label: String {
        switch self {
        case .growingUp: return "Growing up"
        case .parentAsPerson: return "Your story"
        case .everyday: return "Everyday"
        case .hypothetical: return "What if"
        case .smallDisclosure: return "Small things"
        }
    }
}

struct FiresidePrompt: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    let category: FiresideCategory
    let text: String
}

/// The question list. Loaded from FiresidePrompts.json in the bundle, with the same list
/// embedded below as a fallback. Keep the two identical: every phone in the chat must pick
/// from the same list in the same order, or people would see different questions.
enum FiresidePrompts {
    static let all: [FiresidePrompt] = load()

    /// Same seed gives the same prompt on every phone. "parentAsPerson" comes up about once every
    /// 3 rounds; the other 2 rounds draw from the remaining categories.
    /// Uses plain modulo on SeededGenerator output (not `Int.random(in:using:)`) so the result
    /// can't change if the standard library's sampling algorithm ever does.
    static func pick(seed: UInt64) -> FiresidePrompt {
        var generator = SeededGenerator(seed: seed)
        let roll = generator.next() % 3
        let parent = all.filter { $0.category == .parentAsPerson }
        let rest = all.filter { $0.category != .parentAsPerson }
        let pool: [FiresidePrompt]
        if (roll == 0 && !parent.isEmpty) || rest.isEmpty {
            pool = parent
        } else {
            pool = rest
        }
        guard !pool.isEmpty else { return lastResort }
        let index = Int(generator.next() % UInt64(pool.count))
        return pool[index]
    }

    // MARK: Loading

    private static func load() -> [FiresidePrompt] {
        guard let url = Bundle.main.url(forResource: "FiresidePrompts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([FiresidePrompt].self, from: data),
              !decoded.isEmpty
        else { return embedded }
        #if DEBUG
        if decoded.count != embedded.count {
            print("Fireside: FiresidePrompts.json and the embedded fallback differ in length. Keep them identical.")
        }
        #endif
        return decoded.sorted { $0.id < $1.id }
    }

    private static let lastResort = FiresidePrompt(
        id: 25, category: .smallDisclosure, text: "What's something small that made you laugh today?"
    )

    /// Verbatim copy of FiresidePrompts.json, in id order.
    static let embedded: [FiresidePrompt] = [
        FiresidePrompt(id: 1, category: .growingUp, text: "Growing up, who was most likely to burn the toast and pretend it was meant to be like that?"),
        FiresidePrompt(id: 2, category: .growingUp, text: "Growing up, who was most likely to get us lost on a \"shortcut\"?"),
        FiresidePrompt(id: 3, category: .growingUp, text: "Growing up, who was most likely to fall asleep first on the sofa?"),
        FiresidePrompt(id: 4, category: .growingUp, text: "Growing up, who was most likely to eat the last biscuit and deny everything?"),
        FiresidePrompt(id: 5, category: .growingUp, text: "Growing up, who was most likely to be told off by a teacher — and for what?"),
        FiresidePrompt(id: 6, category: .parentAsPerson, text: "What was your first job, and what was the worst part of it?"),
        FiresidePrompt(id: 7, category: .parentAsPerson, text: "What did you want to be when you were my age?"),
        FiresidePrompt(id: 8, category: .parentAsPerson, text: "What was your favourite song at my age — and did you actually like it, or just pretend to?"),
        FiresidePrompt(id: 9, category: .parentAsPerson, text: "Who was your best friend growing up, and what trouble did you two get into?"),
        FiresidePrompt(id: 10, category: .parentAsPerson, text: "What's something you're proud of that I probably don't know about?"),
        FiresidePrompt(id: 11, category: .parentAsPerson, text: "What was your first car, and what was wrong with it?"),
        FiresidePrompt(id: 12, category: .parentAsPerson, text: "How did you and Mum/Dad actually meet — the real version, not the polite one?"),
        FiresidePrompt(id: 13, category: .everyday, text: "What did you have for lunch today, and was it a good decision?"),
        FiresidePrompt(id: 14, category: .everyday, text: "What's the best meal you've ever made, and what's the worst?"),
        FiresidePrompt(id: 15, category: .everyday, text: "What food did you hate as a kid that you love now — or still hate?"),
        FiresidePrompt(id: 16, category: .everyday, text: "What's in your fridge right now that should probably be thrown out?"),
        FiresidePrompt(id: 17, category: .everyday, text: "What are you watching at the moment, and is it actually good?"),
        FiresidePrompt(id: 18, category: .everyday, text: "What's the most useful thing in your kitchen?"),
        FiresidePrompt(id: 19, category: .hypothetical, text: "If you could have dinner with anyone, living or dead, who would it be and why?"),
        FiresidePrompt(id: 20, category: .hypothetical, text: "If you won the lottery tomorrow, what's the first silly thing you'd buy?"),
        FiresidePrompt(id: 21, category: .hypothetical, text: "If you could live anywhere for a year, where would you go?"),
        FiresidePrompt(id: 22, category: .hypothetical, text: "If you had to eat one meal for the rest of your life, what would it be?"),
        FiresidePrompt(id: 23, category: .hypothetical, text: "If you could swap lives with anyone in the family for a day, who would it be?"),
        FiresidePrompt(id: 24, category: .hypothetical, text: "If you were a contestant on a cooking show, what would you cook — and would you survive the first round?"),
        FiresidePrompt(id: 25, category: .smallDisclosure, text: "What's something small that made you laugh today?"),
        FiresidePrompt(id: 26, category: .smallDisclosure, text: "What's something you're looking forward to this week?"),
        FiresidePrompt(id: 27, category: .smallDisclosure, text: "What's a song that always puts you in a good mood?"),
        FiresidePrompt(id: 28, category: .smallDisclosure, text: "What's the best advice you ever got — and did you take it?"),
        FiresidePrompt(id: 29, category: .smallDisclosure, text: "What's something you were wrong about recently?"),
        FiresidePrompt(id: 30, category: .smallDisclosure, text: "What's one thing you'd like to do together sometime — no pressure, just an idea?"),
    ]
}
