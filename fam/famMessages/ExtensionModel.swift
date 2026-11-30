import Foundation
import Observation

/// State and rules for the chat panel. UIKit/Messages plumbing lives in MessagesViewController.
@Observable
@MainActor
final class ExtensionModel {
    enum Notice: Equatable {
        case none
        case resend          // my answer is missing from the latest bubble
        case newerVersion    // bubble from a newer fam
        case unreadable      // corrupt or oversized bubble
        case sendFailed
    }

    var session: GameSession?
    var isExpanded = false
    var notice: Notice = .none
    var hasUnsentReactions = false
    var family = FamilyState()
    var threadID: String?
    var myName: String = FamStore.shared.data.myName

    /// Set by the view controller.
    @ObservationIgnored var conversationParticipants = 2
    @ObservationIgnored var fingerprint: String?
    @ObservationIgnored var sendBubble: (BubblePayload, String) -> Bool = { _, _ in false }
    @ObservationIgnored var requestExpand: () -> Void = {}

    @ObservationIgnored private var participants = 2
    @ObservationIgnored private var lastSent: RoundState?

    private var store: FamStore { FamStore.shared }
    private var myID: String { store.data.myID }

    var needsName: Bool { myName.trimmingCharacters(in: .whitespaces).isEmpty }
    var streak: Int { family.displayStreak() }

    // MARK: - Opening

    /// A bubble was tapped (or arrived while open).
    func open(_ payload: BubblePayload) {
        let merged = store.merge(payload)
        threadID = merged.round.threadID
        family = merged.family
        participants = max(merged.participants, conversationParticipants)
        lastSent = payload.round
        notice = merged.myEntryMissing ? .resend : .none
        hasUnsentReactions = false
        linkThread()
        session = makeSession(merged.round)
    }

    func showError(_ error: BubbleCodec.DecodeError) {
        session = nil
        notice = error == .newerVersion ? .newerVersion : .unreadable
    }

    /// Opened from the + menu with no bubble selected: show this chat's home.
    func showHome() {
        session = nil
        notice = .none
        participants = conversationParticipants
        if let fingerprint, let thread = store.thread(fingerprint: fingerprint) {
            threadID = thread.threadID
            family = thread.family
        } else {
            threadID = nil
            family = FamilyState()
        }
    }

    /// Today's rounds this phone knows about for this chat, oldest first.
    var todaysRounds: [RoundState] {
        guard let thread = store.thread(threadID) else { return [] }
        let today = DayKey.today()
        return thread.rounds.values.filter { $0.day == today }.sorted { $0.roundID < $1.roundID }
    }

    /// The menu's tiles: games the family has switched on, in catalog order.
    var menuGames: [GameID] {
        let on = family.enabledGames.isEmpty ? GameID.allCases : family.enabledGames
        return GameID.allCases.filter { on.contains($0) }
    }

    /// A tile in the menu: resume today's unfinished round of that game, or start a new one.
    func play(_ game: GameID) { begin(game: game) }

    /// "Random game": the seeded, like-weighted pick.
    func playRandom() { begin(game: nil) }

    /// Back into a round I haven't finished (the "waiting for you" row).
    func resume(_ round: RoundState) {
        lastSent = round
        session = makeSession(round)
        requestExpand()
    }

    /// The bubble goes out when I finish my turn.
    private func begin(game: GameID?) {
        let thread = store.thread(threadID)
        let tid = thread?.threadID ?? UUID().uuidString
        let today = DayKey.today()
        participants = max(conversationParticipants, thread?.participants ?? 1)

        let knownRounds: [RoundState] = thread.map { Array($0.rounds.values) } ?? []
        var fam = FamilyLedger.fold(thread?.family ?? family, rounds: knownRounds, participants: participants)
        let todays = todaysRounds

        if let game, let unfinished = todays.first(where: { $0.gameID == game && $0.entries[myID] == nil }) {
            threadID = tid
            family = fam
            resume(unfinished)
            return
        }

        let round = RoundFactory.makeRound(threadID: tid, day: today, slot: todays.count, family: fam, game: game)
        if let known = thread?.rounds[round.roundID], known.gameID == round.gameID {
            // Another phone already started this exact round: join it instead of starting over.
            threadID = tid
            family = fam
            resume(known)
            return
        }
        fam.recentGames.append(round.gameID)
        fam.recentGames = Array(fam.recentGames.suffix(6))
        threadID = tid
        family = fam
        lastSent = nil
        store.save(round: round, family: fam, participants: participants)
        linkThread()
        session = makeSession(round)
        requestExpand()
    }

    func saveName(_ name: String) {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        guard !clean.isEmpty else { return }
        store.update { $0.myName = clean }
        myName = clean
        if let session {
            session.context = GameContext(myID: myID, myName: clean, participantCount: participants)
        }
    }

    // MARK: - Sending

    func resend() {
        guard let round = session?.round else { return }
        send(round, summary: "\(displayName) re-sent their answer")
    }

    func sendReactions() {
        guard let round = session?.round else { return }
        send(round, summary: "\(displayName) reacted in \(GameCatalog.info(round.gameID).title)")
    }

    private func handleChange(_ round: RoundState) {
        store.save(round: round, family: family, participants: participants)
        let justPlayed = round.entries[myID] != nil && lastSent?.entries[myID] == nil
        if justPlayed || notice == .resend {
            send(round, summary: "\(displayName) played \(GameCatalog.info(round.gameID).title)")
        } else {
            hasUnsentReactions = true     // reactions and votes wait for one "Send" tap — no notification spam
        }
    }

    private func send(_ round: RoundState, summary: String) {
        let payload = BubblePayload(round: round, family: family, participants: participants)
        if sendBubble(payload, summary) {
            lastSent = round
            hasUnsentReactions = false
            notice = .none
        } else {
            notice = .sendFailed
        }
    }

    // MARK: - Helpers

    private var displayName: String { needsName ? "Someone" : myName }

    private func makeSession(_ round: RoundState) -> GameSession {
        let s = GameSession(context: GameContext(myID: myID, myName: displayName, participantCount: participants),
                            round: round)
        s.onChange = { [weak self] updated in self?.handleChange(updated) }
        return s
    }

    private func linkThread() {
        guard let fingerprint, let threadID else { return }
        ThreadResolver.link(fingerprint: fingerprint, to: threadID)
    }
}
