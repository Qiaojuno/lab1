import SwiftUI

/// DRAW: nobody has drawn today and I haven't played, so I'm the artist.
/// Intro card first (the clock doesn't run until I tap), then 60 seconds on the canvas.
struct SketchyDrawPhase: View {
    let session: GameSession
    private let keys: SketchyKeys
    private let word: String

    @State private var timer: TurnTimer
    @State private var started: Bool
    @State private var strokes: [SketchyStroke] = []
    @State private var active: SketchyStroke? = nil
    @State private var cleared: [SketchyStroke] = []
    @State private var pointsUsed = 0
    @State private var restored = false
    @State private var submitted = false
    @State private var packFailed = false

    /// Capture caps (well above what fits in 60 seconds of normal drawing).
    private static let maxStrokes = SketchyCodec.maxStrokes
    private static let maxCapturedPoints = 12_000
    /// Single charcoal ink, one brush (the codec still carries ink/size for later).
    private static let ink = 0
    private static let brush = 0

    init(session: GameSession) {
        self.session = session
        let keys = SketchyKeys(roundID: session.round.roundID, playerID: session.context.myID)
        self.keys = keys
        var rng = SeededGenerator(seed: session.round.seed)
        self.word = SketchyWords.word(using: &rng)
        _timer = State(initialValue: TurnTimer(limit: SketchyGame.drawSeconds, key: keys.drawTimer))
        _started = State(initialValue: UserDefaults.standard.bool(forKey: keys.drawStarted))
    }

    private var tint: Color { SketchyStyle.tint }
    private var canStartStroke: Bool {
        !submitted && strokes.count < Self.maxStrokes && pointsUsed < Self.maxCapturedPoints
    }
    private var canUndo: Bool { !strokes.isEmpty || !cleared.isEmpty }

    var body: some View {
        ZStack {
            if started {
                canvasScreen
                    .transition(.opacity)
            } else {
                intro
                    .transition(.opacity)
            }
        }
        .onAppear {
            if started { resume() }
        }
        .onDisappear { timer.stop() }
    }

    // MARK: Intro

    private var intro: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.l) {
                GameHeader(info: SketchyGame.info, subtitle: "Today's game")
                SketchyIntroCard(
                    kicker: "you're the artist today",
                    headline: "Draw the secret word. The family guesses.",
                    detail: "You get 60 seconds. Your clock starts when you tap.",
                    buttonTitle: "Show my word",
                    buttonSymbol: "eye",
                    action: begin
                )
                SketchyRuleList(rules: [
                    SketchyRule(symbol: "lock.fill", text: "Only you see the word. Everyone else finds out after their turn."),
                    SketchyRule(symbol: "scribble", text: "Pictures only: no letters or numbers."),
                    SketchyRule(symbol: "flame.fill", text: "You earn 50 for every person who guesses it."),
                ])
                WaitingFooter(session: session)
            }
            .padding(HF.Space.m)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: Canvas

    private var canvasScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.m) {
                wordHeader
                TurnTimerBar(timer: timer, tint: tint)
                VStack(spacing: 0) {
                    SketchyPad(
                        strokes: strokes,
                        active: $active,
                        ink: Self.ink,
                        size: Self.brush,
                        canStartStroke: canStartStroke,
                        onCommit: commitActive
                    )
                    .allowsHitTesting(!submitted)
                    toolbar
                }
                .background(HF.Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous))
                if packFailed {
                    Text("Couldn't pack your drawing. Tap Done to try again.")
                        .font(HF.Typeface.caption)
                        .foregroundStyle(HF.Palette.ember)
                }
            }
            .padding(.horizontal, HF.Space.m)
            .padding(.vertical, HF.Space.s)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var wordHeader: some View {
        HStack(alignment: .bottom, spacing: HF.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text("DRAW THIS")
                    .font(HF.Typeface.caption)
                    .tracking(1.2)
                    .foregroundStyle(tint)
                Text(word.capitalized)
                    .font(HF.Typeface.display)
                    .foregroundStyle(HF.Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
            HFPill(text: "Only you", symbol: "eye.slash", tint: HF.Palette.textSecondary)
                .padding(.bottom, HF.Space.xs)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Draw this: \(word). Only you can see it.")
    }

    /// One ink, one brush: undo, clear, done.
    private var toolbar: some View {
        HStack(spacing: HF.Space.xs) {
            toolButton("arrow.uturn.backward", label: "Undo", enabled: canUndo, action: undo)
            toolButton("trash", label: "Clear drawing", enabled: !strokes.isEmpty, action: clearAll)
            Spacer(minLength: HF.Space.s)
            doneButton
        }
        .padding(HF.Space.s)
    }

    private func toolButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: HF.minTap, height: HF.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .accessibilityLabel(label)
    }

    private var doneButton: some View {
        let enabled = !strokes.isEmpty && !submitted
        return Button(action: finish) {
            Label("Done", systemImage: "checkmark")
                .font(HF.Typeface.bodyBold)
                .foregroundStyle(Color.white)
                .padding(.horizontal, HF.Space.m)
                .frame(minHeight: HF.minTap)
                .background(Capsule().fill(tint))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityHint("Sends your drawing to the family")
    }

    // MARK: Actions

    private func begin() {
        UserDefaults.standard.set(true, forKey: keys.drawStarted)
        withAnimation(.easeInOut(duration: 0.25)) { started = true }
        resume()
    }

    /// Starts (or resumes) the clock. Restores an in-progress drawing so leaving the chat
    /// mid-turn doesn't wipe the page; the clock kept running meanwhile.
    private func resume() {
        guard !submitted else { return }
        if !restored {
            restored = true
            if let saved = UserDefaults.standard.data(forKey: keys.drawProgress),
               let savedStrokes = SketchyCodec.decode(saved) {
                strokes = savedStrokes
                recount()
            }
        }
        timer.onExpire = { finish() }
        timer.start()
    }

    private func commitActive() {
        guard let stroke = active else { return }
        active = nil
        strokes.append(stroke)
        pointsUsed += stroke.points.count
        cleared = []
        saveProgress()
    }

    private func undo() {
        if strokes.isEmpty && !cleared.isEmpty {
            strokes = cleared
            cleared = []
        } else if !strokes.isEmpty {
            strokes.removeLast()
        }
        recount()
        saveProgress()
    }

    /// Clearing can be undone, so no confirmation dialog eating into the 60 seconds.
    private func clearAll() {
        guard !strokes.isEmpty else { return }
        cleared = strokes
        strokes = []
        recount()
        saveProgress()
    }

    private func recount() {
        pointsUsed = strokes.reduce(0) { $0 + $1.points.count }
    }

    private func saveProgress() {
        guard !submitted, let data = SketchyCodec.encode(strokes) else { return }
        UserDefaults.standard.set(data, forKey: keys.drawProgress)
    }

    /// Done button or the clock running out: send whatever is on the page.
    private func finish() {
        guard !submitted else { return }
        commitActive()
        timer.stop()
        guard let drawing = SketchyCodec.encode(strokes),
              let sealed = SketchySecret.seal(word, roundID: session.round.roundID) else {
            packFailed = true
            return
        }
        submitted = true
        packFailed = false
        let setup = SketchySetup(v: SketchySetup.version, w: sealed, n: SketchyWords.parts(of: word), d: drawing)
        let elapsed = timer.elapsed
        SketchyDrawPhase.discardDraft(keys)
        session.submitAsHost(setup: setup, entry: SketchyEntry.drawer, score: 0, elapsed: elapsed)
    }

    /// Forgets this phone's in-progress drawing and draw clock for the round.
    @MainActor
    static func discardDraft(_ keys: SketchyKeys) {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: keys.drawProgress)
        defaults.removeObject(forKey: keys.drawStarted)
        TurnTimer.clear(key: keys.drawTimer)
    }
}
