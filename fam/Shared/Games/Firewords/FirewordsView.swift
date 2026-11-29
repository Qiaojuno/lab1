import SwiftUI
import UIKit

/// Entry point. Play until I've submitted, then the results.
@MainActor
struct FirewordsView: View {
    let session: GameSession

    /// My letters from this sitting, so the results can show my own board with letters.
    /// Memory only (letters never leave the phone); after a reopen the results show colours.
    @State private var finished: FirewordsFinishedBoard? = nil

    init(session: GameSession) {
        self.session = session
    }

    var body: some View {
        ZStack {
            HF.Palette.background.ignoresSafeArea()
            if session.hasPlayed {
                FirewordsRevealView(session: session, myGuesses: myGuesses)
                    .transition(.opacity)
            } else {
                FirewordsPlayView(session: session) { guesses in
                    finished = FirewordsFinishedBoard(roundID: session.round.roundID, guesses: guesses)
                }
                .id(session.round.roundID)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: session.hasPlayed)
        .environment(\.colorScheme, .dark)
    }

    private var myGuesses: [String] {
        guard let finished, finished.roundID == session.round.roundID else { return [] }
        return finished.guesses
    }
}

struct FirewordsFinishedBoard: Equatable {
    let roundID: String
    let guesses: [String]
}

// MARK: - Play phase

@MainActor
struct FirewordsPlayView: View {
    let session: GameSession
    let onFinish: ([String]) -> Void

    @State private var board: FirewordsBoard
    @State private var timer: TurnTimer
    @State private var didStart = false

    init(session: GameSession, onFinish: @escaping ([String]) -> Void) {
        self.session = session
        self.onFinish = onFinish
        let answer = FirewordsGame.answer(seed: session.round.seed)
        let saved = FirewordsProgressStore.load(roundID: session.round.roundID, userID: session.context.myID)
        _board = State(initialValue: FirewordsBoard(answer: answer, saved: saved))
        _timer = State(initialValue: TurnTimer(
            limit: FirewordsGame.info.turnSeconds,
            key: "\(session.round.roundID).\(session.context.myID).play"
        ))
    }

    var body: some View {
        GeometryReader { proxy in
            if proxy.size.height < FirewordsMetrics.minimumHeight {
                // Compact Messages panel: the board can't fit, so don't start the clock yet.
                compactPrompt
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            } else {
                let metrics = FirewordsMetrics(size: proxy.size)
                VStack(spacing: metrics.sectionGap) {
                    header
                        .padding(.horizontal, HF.Space.s)
                    FirewordsGrid(board: board, tile: metrics.tile)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .top) {
                            ZStack { toast }
                                .animation(.easeOut(duration: 0.18), value: board.toast)
                        }
                    FirewordsKeyboard(
                        states: board.keyStates,
                        unit: metrics.keyUnit,
                        keyHeight: metrics.keyHeight,
                        enterReady: board.isRowFull && board.canType,
                        onLetter: { letter in board.add(letter) },
                        onDelete: { board.deleteLast() },
                        onEnter: { pressEnter() }
                    )
                }
                .padding(.horizontal, metrics.sidePadding)
                .padding(.vertical, HF.Space.s)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .onAppear { startTurn() }
            }
        }
        .sensoryFeedback(.error, trigger: board.shakes)
        .sensoryFeedback(.success, trigger: board.celebrations)
    }

    private var compactPrompt: some View {
        VStack(alignment: .leading, spacing: HF.Space.m) {
            GameHeader(info: FirewordsGame.info, subtitle: "Five letters · six tries · 3:00")
            Text("Expand to play. Your clock starts when the board opens.")
                .font(HF.Typeface.body)
                .foregroundStyle(HF.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(HF.Space.m)
    }

    private var header: some View {
        VStack(spacing: HF.Space.s) {
            GameHeader(info: FirewordsGame.info)
                .overlay(alignment: .trailing) {
                    if session.playedCount > 0 {
                        HFPill(text: "\(session.playedCount) played",
                               symbol: "person.2.fill",
                               tint: HF.Palette.textSecondary)
                    }
                }
            TurnTimerBar(timer: timer, tint: FirewordsGame.info.tint)
        }
    }

    @ViewBuilder
    private var toast: some View {
        if let message = board.toast {
            Text(message)
                .font(HF.Typeface.bodyBold)
                .foregroundStyle(Color.black)
                .padding(.horizontal, HF.Space.m)
                .padding(.vertical, HF.Space.s)
                .background(Capsule().fill(HF.Palette.textPrimary))
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                .allowsHitTesting(false)
                .accessibilityHidden(true) // announced instead, see pressEnter()
        }
    }

    // MARK: Turn flow

    private func startTurn() {
        guard !didStart, !session.hasPlayed else { return }
        didStart = true
        let b = self.board
        let t = self.timer
        let s = self.session
        let done = self.onFinish
        // Restored a finished board (closed during the last flip): just send it.
        if b.isOver {
            timer.start()   // reads the saved start time, so the score uses the real clock
            timer.stop()
            FirewordsPlayView.finish(board: b, timer: t, session: s, onFinish: done)
            return
        }
        timer.onExpire = { [weak b, weak t, weak s] in
            guard let b, let t, let s else { return }
            b.expire()
            FirewordsPlayView.finish(board: b, timer: t, session: s, onFinish: done)
        }
        timer.start()
    }

    private func pressEnter() {
        let outcome = board.enter(words: FirewordsWords.shared)
        if outcome == .scored || outcome == .solved || outcome == .failed {
            FirewordsProgressStore.save(board.guessWords, roundID: session.round.roundID,
                                        userID: session.context.myID)
        }
        switch outcome {
        case .rejected:
            if let message = board.toast {
                UIAccessibility.post(notification: .announcement, argument: message)
            }
        case .solved, .failed:
            // Stop the clock the moment the last row is in; the flip doesn't count against you.
            timer.stop()
            finishAfterReveal()
        case .scored, .ignored:
            break
        }
    }

    /// Let the last row land, say something nice (or show the word), then hand over to results.
    private func finishAfterReveal() {
        let b = self.board
        let t = self.timer
        let s = self.session
        let done = self.onFinish
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: FirewordsTiming.nanos(FirewordsTiming.rowReveal + 0.15))
            let message = b.solved ? FirewordsPlayView.praise(forGuesses: b.guesses.count) : b.answerText
            b.showToast(message, seconds: FirewordsTiming.celebrate + 0.5)
            UIAccessibility.post(notification: .announcement, argument: message)
            try? await Task.sleep(nanoseconds: FirewordsTiming.nanos(FirewordsTiming.celebrate))
            FirewordsPlayView.finish(board: b, timer: t, session: s, onFinish: done)
        }
    }

    static func finish(board: FirewordsBoard, timer: TurnTimer, session: GameSession,
                       onFinish: ([String]) -> Void) {
        guard !board.didSubmit, !session.hasPlayed else { return }
        board.didSubmit = true
        timer.stop()
        onFinish(board.guessWords)
        let score = FirewordsGame.score(solved: board.solved,
                                        guessesUsed: board.guesses.count,
                                        remaining: timer.remaining)
        session.submit(board.entry, score: score, elapsed: timer.elapsed)
        timer.clear()
        FirewordsProgressStore.clear(roundID: session.round.roundID, userID: session.context.myID)
    }

    static func praise(forGuesses count: Int) -> String {
        switch count {
        case 1: return "Unreal"
        case 2: return "Brilliant"
        case 3: return "Lovely"
        case 4: return "Nice one"
        case 5: return "Solid"
        default: return "Just in time"
        }
    }
}

// MARK: - Board grid

@MainActor
struct FirewordsGrid: View {
    let board: FirewordsBoard
    let tile: CGFloat

    var body: some View {
        VStack(spacing: FirewordsLayout.tileGap) {
            ForEach(0..<FirewordsGame.maxGuesses, id: \.self) { row in
                HStack(spacing: FirewordsLayout.tileGap) {
                    ForEach(0..<FirewordsGame.wordLength, id: \.self) { col in
                        FirewordsTile(
                            letter: letter(row: row, col: col),
                            mark: mark(row: row, col: col),
                            size: tile,
                            flipDelay: Double(col) * FirewordsTiming.flipStagger
                        )
                    }
                }
                // Every row shares the counter; only the row being typed actually moves.
                .modifier(FirewordsShake(
                    travel: row == board.guesses.count ? 10 : 0,
                    animatableData: CGFloat(board.shakes)
                ))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(rowLabel(row))
            }
        }
        .animation(.linear(duration: 0.36), value: board.shakes)
    }

    private func letter(row: Int, col: Int) -> Character? {
        if row < board.guesses.count {
            let guess = board.guesses[row]
            return col < guess.count ? guess[col] : nil
        }
        if row == board.guesses.count, col < board.current.count {
            return board.current[col]
        }
        return nil
    }

    private func mark(row: Int, col: Int) -> FirewordsMark? {
        guard row < board.marks.count else { return nil }
        let rowMarks = board.marks[row]
        return col < rowMarks.count ? rowMarks[col] : nil
    }

    private func rowLabel(_ row: Int) -> String {
        if row < board.guesses.count, row < board.marks.count {
            return FirewordsSpeech.row(row, letters: board.guesses[row], marks: board.marks[row])
        }
        if row == board.guesses.count, !board.current.isEmpty {
            let typed = board.current.map { String($0) }.joined(separator: " ")
            return "Guess \(row + 1), typing: \(typed)"
        }
        return "Guess \(row + 1), empty"
    }
}

// MARK: - Previews

#Preview("Play") {
    FirewordsView(session: GameSession.preview(.firewords))
}

#Preview("Results") {
    let me = FirewordsEntry(codes: ["AAPAA", "APCAA", "CCCAA", "CCCCC"], solved: true)
    let mom = FirewordsEntry(codes: ["PAAAA", "ACAPA", "ACCAC", "CCCAC", "CCCAC", "CCCPA"], solved: false)
    let dad = FirewordsEntry(codes: ["APAAP", "CCCCC"], solved: true)
    return FirewordsView(session: GameSession.preview(
        .firewords,
        participants: 5,
        entries: [
            "me": PlayerEntry.mock("Nicholas", me, score: 412, elapsed: 88),
            "mom": PlayerEntry.mock("Mom", mom, score: 0, elapsed: 180),
            "dad": PlayerEntry.mock("Dad", dad, score: 561, elapsed: 64),
        ]
    ))
}
