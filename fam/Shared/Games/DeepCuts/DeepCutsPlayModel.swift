import Foundation
import Observation

/// Answers so far, saved on this phone per round so reopening mid-dive resumes at the
/// right question. Not sensitive; never leaves the device. `typed` lets the reveal show
/// you (and only you) what you typed for a miss.
enum DeepCutsProgressStore {
    struct Item: Codable, Equatable {
        var a: String       // canonical answer, "" = not on our list
        var t: Int          // tier 0–6
        var typed: String   // what was typed, capped at 40 characters
        var s: Double       // seconds used on this question
    }

    static func key(roundID: String, userID: String) -> String {
        "hf.deepcuts.progress." + String(roundID.prefix(80)) + "." + String(userID.prefix(80))
    }

    static func load(roundID: String, userID: String) -> [Item] {
        guard let data = UserDefaults.standard.data(forKey: key(roundID: roundID, userID: userID)),
              let items = try? JSONDecoder().decode([Item].self, from: data) else { return [] }
        return Array(items.prefix(DeepCutsEntry.maxQuestions))
    }

    static func save(_ items: [Item], roundID: String, userID: String) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: key(roundID: roundID, userID: userID))
    }

    static func clear(roundID: String, userID: String) {
        UserDefaults.standard.removeObject(forKey: key(roundID: roundID, userID: userID))
    }
}

/// Drives one player's dive: one `TurnTimer` per question, judge, brief tier feedback,
/// next question, then a single `session.submit` at the end.
@Observable
@MainActor
final class DeepCutsPlayModel {
    let session: GameSession
    let questions: [DeepCutsQuestion]

    /// Index of the question on screen (stays put while its feedback shows).
    private(set) var index: Int
    private(set) var items: [DeepCutsProgressStore.Item]
    private(set) var timer: TurnTimer
    /// Non-nil while the tier badge for the last answer is showing.
    private(set) var feedback: DeepCutsJudgement? = nil
    private(set) var isFinished = false
    var input: String = ""

    @ObservationIgnored private var advanceTask: Task<Void, Never>? = nil
    @ObservationIgnored private var hasStarted = false

    /// How long the tier badge shows before the next question.
    private static let feedbackNanoseconds: UInt64 = 1_200_000_000

    init(session: GameSession) {
        self.session = session
        let picked = DeepCutsBank.pick(seed: session.round.seed)
        self.questions = picked
        let saved = DeepCutsProgressStore.load(roundID: session.round.roundID, userID: session.context.myID)
        let resumed = Array(saved.prefix(picked.count))
        self.items = resumed
        self.index = resumed.count
        self.timer = DeepCutsPlayModel.makeTimer(index: resumed.count, session: session)
    }

    // MARK: Reading

    var total: Int { questions.count }
    var currentQuestion: DeepCutsQuestion? { index < questions.count ? questions[index] : nil }
    var depth: Int { items.reduce(0) { $0 + DeepCutsGame.points(forTier: $1.t) } }
    var answeredCount: Int { items.count }
    var totalSeconds: Double { items.reduce(0) { $0 + $1.s } }

    /// Tier per question for the dive log; nil = not answered yet.
    var logTiers: [Int?] {
        (0..<questions.count).map { $0 < items.count ? items[$0].t : nil }
    }

    // MARK: Flow

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        if currentQuestion == nil {
            finish()
        } else {
            startTimer()
        }
    }

    /// Player tapped Dive (or Return). Blank input skips the question for 0 m.
    func submit() {
        guard feedback == nil, !isFinished, let question = currentQuestion else { return }
        timer.stop()
        record(DeepCutsBank.judge(input, for: question), seconds: timer.elapsed)
    }

    private func expire() {
        guard feedback == nil, !isFinished, let question = currentQuestion else { return }
        record(DeepCutsBank.judge(input, for: question, timedOut: true), seconds: timer.limit)
    }

    private func startTimer() {
        timer.onExpire = { [weak self] in
            self?.expire()
        }
        timer.start()
    }

    private func record(_ judgement: DeepCutsJudgement, seconds: Double) {
        let used = min(max(seconds, 0), timer.limit)
        items.append(DeepCutsProgressStore.Item(a: judgement.answer, t: judgement.tier, typed: judgement.typed, s: used))
        DeepCutsProgressStore.save(items, roundID: session.round.roundID, userID: session.context.myID)
        feedback = judgement

        advanceTask?.cancel()
        advanceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: DeepCutsPlayModel.feedbackNanoseconds)
            guard !Task.isCancelled, let self else { return }
            self.advance()
        }
    }

    private func advance() {
        advanceTask = nil
        feedback = nil
        input = ""
        index = items.count
        if index < questions.count {
            timer = DeepCutsPlayModel.makeTimer(index: index, session: session)
            startTimer()
        } else {
            finish()
        }
    }

    private func finish() {
        guard !isFinished, !session.hasPlayed else { return }
        isFinished = true
        timer.stop()
        let n = min(items.count, questions.count)
        let entry = DeepCutsEntry(
            q: questions.prefix(n).map { $0.id },
            a: items.prefix(n).map { $0.a },
            t: items.prefix(n).map { $0.t },
            e: Int(totalSeconds.rounded())
        )
        session.submit(entry, score: entry.baseScore, elapsed: totalSeconds)
        for i in 0..<questions.count {
            TurnTimer.clear(key: "\(session.round.roundID).\(session.context.myID).q\(i)")
        }
    }

    private static func makeTimer(index: Int, session: GameSession) -> TurnTimer {
        TurnTimer(
            limit: DeepCutsGame.info.turnSeconds,
            key: "\(session.round.roundID).\(session.context.myID).q\(index)"
        )
    }
}
