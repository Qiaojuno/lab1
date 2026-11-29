import SwiftUI

/// Entry point: play until I've submitted, then the reveal.
struct DeepCutsView: View {
    let session: GameSession

    var body: some View {
        Group {
            if session.hasPlayed {
                DeepCutsRevealView(session: session)
            } else {
                DeepCutsPlayView(session: session)
                    .id(session.round.roundID)
            }
        }
        .background(HF.Palette.background.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .tint(DeepCutsStyle.foam)
    }
}

// MARK: - Previews

#if DEBUG
enum DeepCutsPreviewData {
    /// A mock entry answering each picked question with the first answer of the given tier (0 = miss).
    static func entry(_ name: String, questions: [DeepCutsQuestion], tiers: [Int], elapsed: Double = 24) -> PlayerEntry {
        var ids: [String] = []
        var answers: [String] = []
        var scored: [Int] = []
        for (question, tier) in zip(questions, tiers) {
            let hit = question.answers.first { $0.tier == tier }
            ids.append(question.id)
            answers.append(hit?.text ?? "")
            scored.append(hit?.tier ?? 0)
        }
        let value = DeepCutsEntry(q: ids, a: answers, t: scored, e: Int(elapsed))
        return PlayerEntry.mock(name, value, score: value.baseScore, elapsed: elapsed)
    }

    /// Clears this phone's saved progress and turn clocks so the play preview starts fresh.
    @MainActor
    static func resetLocalState(_ session: GameSession) {
        let roundID = session.round.roundID
        let myID = session.context.myID
        DeepCutsProgressStore.clear(roundID: roundID, userID: myID)
        for i in 0..<DeepCutsEntry.maxQuestions {
            UserDefaults.standard.removeObject(forKey: "hf.turn.\(roundID).\(myID).q\(i)")
        }
    }
}

#Preview("Deep Cuts · play") {
    let session = GameSession.preview(.deepCuts)
    DeepCutsPreviewData.resetLocalState(session)
    return DeepCutsView(session: session)
}

#Preview("Deep Cuts · reveal") {
    let session = GameSession.preview(.deepCuts, participants: 4)
    let questions = DeepCutsBank.pick(seed: session.round.seed)
    session.round.entries = [
        "me": DeepCutsPreviewData.entry("Nicholas", questions: questions, tiers: [5, 0]),
        "mom": DeepCutsPreviewData.entry("Mom", questions: questions, tiers: [1, 3]),
        "dad": DeepCutsPreviewData.entry("Dad", questions: questions, tiers: [5, 6]),
    ]
    session.round.reactions = ["mom": ["dad": .love]]
    return DeepCutsView(session: session)
}
#endif
