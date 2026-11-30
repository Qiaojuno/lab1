import Foundation

/// One family chat as this phone knows it.
struct ThreadRecord: Codable {
    var threadID: String
    var family: FamilyState
    var participants: Int
    var rounds: [String: RoundState] = [:]      // recent rounds, merged across bubbles
    var sessions: [String: Data] = [:]          // roundID → archived MSSession (so updates replace the bubble)
    var fingerprint: String?                    // this phone's ID for the Messages conversation
}

struct FamData: Codable {
    var myID: String = UUID().uuidString
    var myName: String = ""
    var isHost = false
    var hostThreadID: String?
    var recipients: [String] = []               // host only: phone numbers / emails for the fam chat
    var familyNames: [String: String] = [:]     // host only: recipient handle → display name
    var reminderMinutes: [Int] = [19 * 60]      // host only: minutes after midnight, one per daily game
    var sentSlots: [String] = []                // "day.slot" the host has already sent
    var threads: [String: ThreadRecord] = [:]
}

/// Local storage shared by the app and the chat extension (App Group container), saved as an
/// encrypted file — not UserDefaults, which is plaintext and lands in backups (OWASP MASTG).
/// Holds names, answers and family phone numbers, so nothing here is ever logged.
@MainActor
final class FamStore {
    static let shared = FamStore()
    static let appGroup = "group.com.qiaojuno.fam"
    static let keepDays = 14

    private(set) var data: FamData
    private let fileURL: URL

    private init() {
        let fm = FileManager.default
        let base = fm.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroup)
            ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Library/Application Support/fam", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("fam.json")
        data = Self.read(fileURL) ?? FamData()
    }

    /// Re-reads from disk first, because the app and the extension both write this file.
    func update(_ change: (inout FamData) -> Void) {
        var fresh = Self.read(fileURL) ?? data
        change(&fresh)
        data = fresh
        guard let encoded = try? JSONEncoder().encode(fresh) else { return }
        try? encoded.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func reload() { data = Self.read(fileURL) ?? data }

    private static func read(_ url: URL) -> FamData? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(FamData.self, from: raw)
    }

    // MARK: - Rounds

    struct MergeResult {
        let round: RoundState
        let family: FamilyState
        let participants: Int
        /// True when this phone has my answer but the incoming bubble lost it (two people played at once).
        let myEntryMissing: Bool
    }

    /// Merges an incoming bubble with everything this phone has seen for that round.
    func merge(_ payload: BubblePayload) -> MergeResult {
        let myID = data.myID
        var result = MergeResult(round: payload.round, family: payload.family,
                                 participants: payload.participants, myEntryMissing: false)
        update { d in
            let threadID = payload.round.threadID
            var thread = d.threads[threadID]
                ?? ThreadRecord(threadID: threadID, family: payload.family, participants: payload.participants)
            let cached = thread.rounds[payload.round.roundID]
            let merged = Self.mergeRounds(cached: cached, incoming: payload.round, myID: myID)
            thread.rounds[merged.roundID] = merged
            thread.family = thread.family.merged(with: payload.family)
            thread.participants = max(1, payload.participants)
            Self.prune(&thread)
            d.threads[threadID] = thread
            let missing = cached?.entries[myID] != nil && payload.round.entries[myID] == nil
            result = MergeResult(round: merged, family: thread.family,
                                 participants: thread.participants, myEntryMissing: missing)
        }
        return result
    }

    func save(round: RoundState, family: FamilyState, participants: Int) {
        update { d in
            var thread = d.threads[round.threadID]
                ?? ThreadRecord(threadID: round.threadID, family: family, participants: participants)
            thread.rounds[round.roundID] = Self.mergeRounds(cached: thread.rounds[round.roundID],
                                                           incoming: round, myID: d.myID)
            thread.family = thread.family.merged(with: family)
            thread.participants = max(1, participants)
            Self.prune(&thread)
            d.threads[round.threadID] = thread
        }
    }

    func thread(_ id: String?) -> ThreadRecord? {
        guard let id else { return nil }
        return data.threads[id]
    }

    func thread(fingerprint: String) -> ThreadRecord? {
        data.threads.values.first { $0.fingerprint == fingerprint }
    }

    /// Union of entries; my own entry and my own reactions always come from this phone.
    static func mergeRounds(cached: RoundState?, incoming: RoundState, myID: String) -> RoundState {
        guard let cached, cached.roundID == incoming.roundID, cached.gameID == incoming.gameID else { return incoming }
        var out = incoming
        for (id, entry) in cached.entries where out.entries[id] == nil || id == myID {
            out.entries[id] = entry
        }
        for (target, cachedMap) in cached.reactions {
            var map = out.reactions[target] ?? [:]
            for (reactor, reaction) in cachedMap where map[reactor] == nil || reactor == myID {
                map[reactor] = reaction
            }
            out.reactions[target] = map
        }
        if out.hostID == nil, cached.hostID != nil {     // first host wins
            out.hostID = cached.hostID
            out.hostData = cached.hostData
        }
        return out
    }

    private static func prune(_ thread: inout ThreadRecord) {
        let cutoff = DayKey.adding(-keepDays, to: DayKey.today())
        thread.rounds = thread.rounds.filter { $0.value.day >= cutoff }
        let kept = Set(thread.rounds.keys)
        thread.sessions = thread.sessions.filter { kept.contains($0.key) }
    }
}
