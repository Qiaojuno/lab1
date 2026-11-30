import Foundation
import Messages
import Observation

/// The companion app: onboarding, the host's send flow, reminders and family settings.
@Observable
@MainActor
final class AppModel {
    enum Stage: Equatable { case name, role, family, reminders, memberReady, home }

    var stage: Stage
    var data: FamData
    var family: [ContactPickerPresenter.Picked] = []
    var alert: String?
    /// The "Pick today's game" sheet. `pickingSlot` is the reminder's slot, if one opened it.
    var isPickingGame = false
    var pickingSlot: Int?

    private var store: FamStore { FamStore.shared }

    init() {
        TurnTimer.prune()
        let d = FamStore.shared.data
        data = d
        if d.myName.isEmpty {
            stage = .name
        } else if d.isHost && d.hostThreadID == nil {
            stage = .family
        } else {
            stage = .home
        }
        family = d.recipients.map { ContactPickerPresenter.Picked(name: d.familyNames[$0] ?? $0, handle: $0) }
    }

    func refresh() {
        store.reload()
        data = store.data
    }

    // MARK: - Derived

    /// The family thread this phone shows: the host's own, or the most recently played.
    var thread: ThreadRecord? {
        if let id = data.hostThreadID, let t = data.threads[id] { return t }
        return data.threads.values.max { latestDay($0) < latestDay($1) }
    }

    var familyState: FamilyState { thread?.family ?? FamilyState() }
    var streak: Int { familyState.displayStreak() }
    var isHost: Bool { data.isHost }

    var todaySentCount: Int {
        let today = DayKey.today()
        return data.sentSlots.filter { $0.hasPrefix(today + ".") }.count
    }

    var allSentToday: Bool { todaySentCount >= familyState.gamesPerDay }

    /// The menu's tiles: games the family has switched on, in catalog order.
    var menuGames: [GameID] {
        let enabled = familyState.enabledGames
        let on = enabled.isEmpty ? GameID.allCases : enabled
        return GameID.allCases.filter { on.contains($0) }
    }

    private func latestDay(_ thread: ThreadRecord) -> String {
        thread.rounds.values.map(\.day).max() ?? ""
    }

    // MARK: - Onboarding

    func saveName(_ name: String) {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        guard !clean.isEmpty else { return }
        store.update { $0.myName = clean }
        refresh()
        stage = .role
    }

    func chooseRole(host: Bool) {
        store.update { $0.isHost = host }
        refresh()
        stage = host ? .family : .memberReady
    }

    func setFamily(_ picked: [ContactPickerPresenter.Picked]) {
        let unique = Array(Set(picked)).sorted { $0.name < $1.name }
        family = unique
        store.update { d in
            d.recipients = unique.map(\.handle)
            d.familyNames = Dictionary(unique.map { ($0.handle, $0.name) }, uniquingKeysWith: { first, _ in first })
        }
        refresh()
    }

    func finishMemberSetup() { stage = .home }

    // MARK: - Host send flow

    /// Opens the game menu (from Home or a reminder tap).
    func pickGame(slot: Int? = nil) {
        pickingSlot = slot
        isPickingGame = true
    }

    /// Opens the send sheet with the family pre-filled and the chosen game attached.
    /// `game` nil = the seeded random pick.
    func sendNextGame(slot requested: Int? = nil, game: GameID? = nil) {
        guard isHost, !data.recipients.isEmpty else {
            alert = "Pick your family first."
            return
        }
        guard MessageComposePresenter.canSend else {
            alert = "Sending needs a real iPhone with Messages set up."
            return
        }
        let today = DayKey.today()
        let threadID = data.hostThreadID ?? UUID().uuidString
        let existing = data.threads[threadID]
        let participants = data.recipients.count + 1
        let slot = requested.flatMap { $0 >= 0 ? $0 : nil } ?? nextUnsentSlot(today: today)

        var fam = FamilyLedger.fold(existing?.family ?? FamilyState(),
                                    rounds: existing.map { Array($0.rounds.values) } ?? [],
                                    participants: participants)
        let roundID = RoundFactory.roundID(threadID: threadID, day: today, slot: slot, game: game)
        let round: RoundState
        if let known = existing?.rounds[roundID] {
            round = known
        } else {
            round = RoundFactory.makeRound(threadID: threadID, day: today, slot: slot, family: fam, game: game)
            fam.recentGames.append(round.gameID)
            fam.recentGames = Array(fam.recentGames.suffix(6))
        }

        let payload = BubblePayload(round: round, family: fam, participants: participants)
        let title = GameCatalog.info(round.gameID).title
        guard let message = BubbleBuilder.message(for: payload, session: nil,
                                                  summary: "\(data.myName) sent today's \(title)") else {
            alert = "Couldn't build today's game."
            return
        }

        MessageComposePresenter.present(recipients: data.recipients, message: message) { [weak self] sent in
            guard let self, sent else { return }
            self.store.update { d in
                d.hostThreadID = threadID
                let key = "\(today).\(slot)"
                if !d.sentSlots.contains(key) { d.sentSlots.append(key) }
                d.sentSlots = Array(d.sentSlots.suffix(60))
            }
            self.store.save(round: round, family: fam, participants: participants)
            self.refresh()
            if self.stage == .family { self.stage = .reminders }
            Task { await self.rescheduleReminders() }
        }
    }

    private func nextUnsentSlot(today: String) -> Int {
        let perDay = familyState.gamesPerDay
        for slot in 0..<perDay where !data.sentSlots.contains("\(today).\(slot)") { return slot }
        return perDay   // every planned game is out: this one is a bonus
    }

    // MARK: - Settings (host)

    func updateSettings(_ change: (inout FamilyState) -> Void) {
        guard let id = data.hostThreadID else { return }
        store.update { d in
            guard var thread = d.threads[id] else { return }
            change(&thread.family)
            thread.family.settingsUpdatedAt = .now
            thread.family.sanitize()
            d.threads[id] = thread
        }
        refresh()
        Task { await rescheduleReminders() }
    }

    func setReminder(slot: Int, minutes: Int) {
        store.update { d in
            while d.reminderMinutes.count <= slot { d.reminderMinutes.append((d.reminderMinutes.last ?? 18 * 60) + 120) }
            d.reminderMinutes[slot] = min(max(minutes, 0), 24 * 60 - 1)
        }
        refresh()
        Task { await rescheduleReminders() }
    }

    func enableReminders() async {
        let granted = await HostReminders.requestAuthorization()
        if !granted { alert = "Reminders are off. You can turn them on in Settings → Notifications." }
        await rescheduleReminders()
        stage = .home
    }

    func rescheduleReminders() async {
        guard isHost else { return }
        let minutes = data.reminderMinutes.isEmpty ? [19 * 60] : data.reminderMinutes
        await HostReminders.reschedule(minutes: minutes, gamesPerDay: familyState.gamesPerDay,
                                       sentSlots: Set(data.sentSlots))
    }
}
