import Foundation

/// How the family streak counts. Switchable by the host.
enum StreakMode: String, Codable, CaseIterable, Identifiable {
    case strict         // days in a row everyone played; one missed day resets it
    case grace          // like strict, but one missed day a week is forgiven
    case weekly         // days everyone played this week
    case runningTotal   // days everyone played, ever; never resets

    var id: String { rawValue }

    var title: String {
        switch self {
        case .strict: return "Streak"
        case .grace: return "Streak with a skip day"
        case .weekly: return "This week"
        case .runningTotal: return "Days together"
        }
    }

    var detail: String {
        switch self {
        case .strict: return "Days in a row everyone played. Resets after a missed day."
        case .grace: return "Days in a row, but one missed day a week is forgiven."
        case .weekly: return "Days this week everyone played. Starts fresh each Monday."
        case .runningTotal: return "Every day everyone played. Never resets."
        }
    }
}

struct GameRating: Codable, Equatable {
    var likes = 0
    var dislikes = 0
    /// Like-rate with a prior of 1 like + 1 dislike, so new games start at 0.5.
    var weight: Double { Double(likes + 1) / Double(likes + dislikes + 2) }
}

/// Family-wide state. Rides inside every bubble so every phone shows the same thing.
struct FamilyState: Codable, Equatable {
    // Host settings (newest `settingsUpdatedAt` wins when two bubbles disagree)
    var enabledGames: [GameID] = GameID.allCases
    var gamesPerDay: Int = 1
    var streakMode: StreakMode = .strict
    var settingsUpdatedAt: Date = .distantPast

    // Ledger (the copy that has folded more rounds wins)
    var streak: Int = 0
    var lastCompleteDay: String?
    var graceUsedWeek: String?
    var ratings: [String: GameRating] = [:]     // GameID.rawValue → votes
    var recentGames: [GameID] = []              // newest last
    var foldedRounds: [String] = []             // roundIDs already counted

    /// Clamp everything after decoding a bubble from another phone.
    mutating func sanitize() {
        gamesPerDay = min(max(gamesPerDay, 1), 3)
        if enabledGames.isEmpty { enabledGames = GameID.allCases }
        enabledGames = Array(enabledGames.prefix(GameID.allCases.count))
        streak = min(max(streak, 0), 100_000)
        recentGames = Array(recentGames.suffix(6))
        foldedRounds = Array(foldedRounds.suffix(40))
        if let day = lastCompleteDay, !DayKey.isValid(day) { lastCompleteDay = nil }
        ratings = ratings.filter { GameID(rawValue: $0.key) != nil }
            .mapValues { GameRating(likes: min(max($0.likes, 0), 10_000), dislikes: min(max($0.dislikes, 0), 10_000)) }
    }

    /// The number to show today. Missed days are applied here, because a missed day
    /// produces no bubble that could reset the stored count.
    func displayStreak(today: String = DayKey.today()) -> Int {
        guard let last = lastCompleteDay, let gap = DayKey.daysBetween(last, today) else { return 0 }
        switch streakMode {
        case .runningTotal:
            return streak
        case .weekly:
            return DayKey.week(last) == DayKey.week(today) ? streak : 0
        case .strict:
            return gap <= 1 ? streak : 0
        case .grace:
            if gap <= 1 { return streak }
            if gap == 2, graceUsedWeek != DayKey.week(today) { return streak }
            return 0
        }
    }

    /// Merge with another copy (from a bubble or the local store).
    func merged(with other: FamilyState) -> FamilyState {
        var result = foldedRounds.count >= other.foldedRounds.count ? self : other
        let settings = settingsUpdatedAt >= other.settingsUpdatedAt ? self : other
        result.enabledGames = settings.enabledGames
        result.gamesPerDay = settings.gamesPerDay
        result.streakMode = settings.streakMode
        result.settingsUpdatedAt = settings.settingsUpdatedAt
        return result
    }
}

/// Folds finished rounds from earlier days into the family state:
/// "Play this again?" votes → ratings, everyone-played days → streak.
enum FamilyLedger {
    static func fold(_ state: FamilyState, rounds: [RoundState], participants: Int,
                     today: String = DayKey.today()) -> FamilyState {
        var s = state
        let pending = rounds
            .filter { $0.day < today && !s.foldedRounds.contains($0.roundID) }
            .sorted { $0.day == $1.day ? $0.roundID < $1.roundID : $0.day < $1.day }
        guard !pending.isEmpty else { return s }

        for round in pending {
            var rating = s.ratings[round.gameID.rawValue] ?? GameRating()
            for entry in round.entries.values {
                if entry.liked == true { rating.likes += 1 }
                if entry.liked == false { rating.dislikes += 1 }
            }
            s.ratings[round.gameID.rawValue] = rating
            s.foldedRounds.append(round.roundID)
        }

        let needed = max(1, participants)
        let completeDays = Set(pending.filter { $0.entries.count >= needed }.map(\.day)).sorted()
        for day in completeDays { s = applyComplete(day: day, to: s) }
        s.sanitize()
        return s
    }

    private static func applyComplete(day: String, to state: FamilyState) -> FamilyState {
        var s = state
        guard let last = s.lastCompleteDay, let gap = DayKey.daysBetween(last, day) else {
            s.streak = 1
            s.lastCompleteDay = day
            return s
        }
        if gap <= 0 { return s }   // already counted this day
        s.lastCompleteDay = day
        switch s.streakMode {
        case .runningTotal:
            s.streak += 1
        case .weekly:
            s.streak = DayKey.week(last) == DayKey.week(day) ? s.streak + 1 : 1
        case .strict:
            s.streak = gap == 1 ? s.streak + 1 : 1
        case .grace:
            if gap == 1 {
                s.streak += 1
            } else if gap == 2, s.graceUsedWeek != DayKey.week(day) {
                s.streak += 1
                s.graceUsedWeek = DayKey.week(day)
            } else {
                s.streak = 1
            }
        }
        return s
    }
}
