import Foundation

/// Picks the day's game: the family's toggles, weighted by their like-rate,
/// with recent games less likely. Seeded by thread + day + slot, so two phones
/// starting the same day at the same time pick the same game.
enum GamePicker {
    static let minimumWeight = 0.15
    static let recentPenalty = 0.3

    static func pick(family: FamilyState, threadID: String, day: String, slot: Int) -> GameID {
        let pool = family.enabledGames.isEmpty ? GameID.allCases : family.enabledGames
        let recent = family.recentGames.suffix(2)
        let weighted: [(game: GameID, weight: Double)] = pool.map { game in
            var w = max(minimumWeight, family.ratings[game.rawValue]?.weight ?? 0.5)
            if pool.count > 1, recent.contains(game) { w *= recentPenalty }
            return (game, w)
        }
        let total = weighted.reduce(0) { $0 + $1.weight }
        guard total > 0, let fallback = weighted.last?.game else { return .fireside }

        var rng = SeededGenerator(seed: StableSeed.make(threadID, day, String(slot)))
        var roll = Double.random(in: 0..<total, using: &rng)
        for item in weighted {
            if roll < item.weight { return item.game }
            roll -= item.weight
        }
        return fallback
    }
}

enum RoundFactory {
    /// Random rounds: `thread.day.slot`, so two phones starting the same slot converge.
    /// Rounds picked from the menu also carry the game (`thread.day.game.slot`), so two phones
    /// that pick different games at the same moment never share a round ID.
    static func roundID(threadID: String, day: String, slot: Int, game: GameID? = nil) -> String {
        guard let game else { return "\(threadID).\(day).\(slot)" }
        return "\(threadID).\(day).\(game.rawValue).\(slot)"
    }

    /// `game` nil = the seeded, like-weighted random pick.
    static func makeRound(threadID: String, day: String, slot: Int, family: FamilyState,
                          game: GameID? = nil) -> RoundState {
        RoundState(threadID: threadID,
                   roundID: roundID(threadID: threadID, day: day, slot: slot, game: game),
                   day: day,
                   gameID: game ?? GamePicker.pick(family: family, threadID: threadID, day: day, slot: slot))
    }
}
