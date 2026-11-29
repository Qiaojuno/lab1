import Foundation
import Observation
import SwiftUI

/// Who is playing on this phone.
struct GameContext {
    let myID: String
    let myName: String
    let participantCount: Int   // everyone in the chat, including me
}

/// Static info each game publishes (hub cards, headers, timers).
struct GameInfo {
    let id: GameID
    let title: String           // "Firewords"
    let tagline: String         // serif card copy: "Five letters. Six tries."
    let symbol: String          // SF Symbol name
    let tint: Color
    let turnSeconds: TimeInterval
}

/// The only object a game view talks to. The integration layer creates it from the
/// tapped bubble and sends the updated bubble when `onChange` fires.
/// Games never touch Messages, storage or the network directly.
@Observable
@MainActor
final class GameSession {
    var context: GameContext
    var round: RoundState

    /// Called after every change that should go out in a bubble (submit, react, vote).
    @ObservationIgnored var onChange: (RoundState) -> Void = { _ in }

    init(context: GameContext, round: RoundState) {
        self.context = context
        self.round = round
    }

    // MARK: Reading

    var myEntry: PlayerEntry? { round.entries[context.myID] }
    var hasPlayed: Bool { myEntry != nil }
    var isHost: Bool { round.hostID == context.myID }
    var hostName: String? { round.hostID.flatMap { round.entries[$0]?.name } }
    var playedCount: Int { round.entries.count }
    var waitingCount: Int { max(0, context.participantCount - round.entries.count) }

    /// Everyone's decoded entries, me first, then by finish time.
    func entries<T: Decodable>(as type: T.Type) -> [DecodedEntry<T>] {
        round.entries.compactMap { id, entry in
            guard let value = entry.decode(type) else { return nil }
            return DecodedEntry(userID: id, entry: entry, value: value, isMe: id == context.myID)
        }
        .sorted { lhs, rhs in
            if lhs.isMe != rhs.isMe { return lhs.isMe }
            return lhs.entry.finishedAt < rhs.entry.finishedAt
        }
    }

    // MARK: Writing

    func submit<E: Encodable>(_ entry: E, score: Int, elapsed: TimeInterval) {
        guard let data = try? JSONEncoder().encode(entry) else { return }
        round.entries[context.myID] = PlayerEntry(
            name: context.myName, data: data, score: score,
            elapsed: elapsed, finishedAt: Date(), liked: nil
        )
        onChange(round)
    }

    /// Spotlight games: the host's setup (e.g. the drawing) and the host's own entry, in one bubble.
    func submitAsHost<S: Encodable, E: Encodable>(setup: S, entry: E, score: Int, elapsed: TimeInterval) {
        guard let setupData = try? JSONEncoder().encode(setup),
              let entryData = try? JSONEncoder().encode(entry) else { return }
        round.hostID = context.myID
        round.hostData = setupData
        round.entries[context.myID] = PlayerEntry(
            name: context.myName, data: entryData, score: score,
            elapsed: elapsed, finishedAt: Date(), liked: nil
        )
        onChange(round)
    }

    func react(to userID: String, with reaction: Reaction?) {
        var forTarget = round.reactions[userID] ?? [:]
        forTarget[context.myID] = reaction
        round.reactions[userID] = forTarget
        onChange(round)
    }

    func myReaction(to userID: String) -> Reaction? {
        round.reactions[userID]?[context.myID]
    }

    func reactionCount(for userID: String, _ reaction: Reaction) -> Int {
        round.reactions[userID]?.values.filter { $0 == reaction }.count ?? 0
    }

    func vote(liked: Bool) {
        guard var entry = round.entries[context.myID] else { return }
        entry.liked = liked
        round.entries[context.myID] = entry
        onChange(round)
    }
}

struct DecodedEntry<T> {
    let userID: String
    let entry: PlayerEntry
    let value: T
    let isMe: Bool
    var name: String { isMe ? "You" : String(entry.name.prefix(30)) }
}

// MARK: - Previews

extension PlayerEntry {
    static func mock<E: Encodable>(_ name: String, _ value: E, score: Int = 0, elapsed: Double = 30) -> PlayerEntry {
        PlayerEntry(name: name, data: (try? JSONEncoder().encode(value)) ?? Data(),
                    score: score, elapsed: elapsed, finishedAt: Date(), liked: nil)
    }
}

extension GameSession {
    /// A session for #Preview. Pass other players' entries keyed by userID; "me" is the local user.
    static func preview(
        _ game: GameID,
        participants: Int = 4,
        entries: [String: PlayerEntry] = [:],
        hostID: String? = nil,
        hostData: Data? = nil
    ) -> GameSession {
        let round = RoundState(
            threadID: "preview-thread", roundID: "preview-round-\(game.rawValue)",
            day: "2026-11-28", gameID: game, hostID: hostID, hostData: hostData, entries: entries
        )
        return GameSession(context: GameContext(myID: "me", myName: "Nicholas", participantCount: participants),
                           round: round)
    }
}
