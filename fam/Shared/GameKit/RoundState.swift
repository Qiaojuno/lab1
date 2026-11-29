import Foundation

enum GameID: String, Codable, CaseIterable, Identifiable {
    case firewords, deepCuts, sketchy, fireside
    var id: String { rawValue }
}

enum Reaction: String, Codable, CaseIterable {
    case love, laugh, tellMeMore
}

/// One person's finished turn. `data` is the game's own Codable entry, JSON-encoded.
struct PlayerEntry: Codable, Equatable {
    var name: String
    var data: Data
    var score: Int
    var elapsed: Double          // seconds this person used
    var finishedAt: Date
    var liked: Bool?             // "Play this again?" vote, nil = not voted

    func decode<T: Decodable>(_ type: T.Type) -> T? {
        try? JSONDecoder().decode(type, from: data)
    }
}

/// The game-agnostic envelope that travels inside the iMessage bubble.
/// Everything in here arrives from other phones: treat it as untrusted input
/// (decode with `try?`, clamp sizes, never crash on bad data).
struct RoundState: Codable, Equatable {
    var v: Int = 1
    var threadID: String
    var roundID: String
    var day: String                         // "2026-11-28", starter's date
    var gameID: GameID
    var hostID: String?                     // spotlight games (Sketchy: the drawer)
    var hostData: Data?                     // game-specific setup, JSON-encoded
    var entries: [String: PlayerEntry] = [:]                // userID → entry
    var reactions: [String: [String: Reaction]] = [:]       // target userID → (reactor userID → reaction)

    /// Same on every phone for this round — use it for any per-round randomness.
    var seed: UInt64 { StableSeed.make(roundID) }

    func hostSetup<T: Decodable>(_ type: T.Type) -> T? {
        guard let hostData else { return nil }
        return try? JSONDecoder().decode(type, from: hostData)
    }
}
