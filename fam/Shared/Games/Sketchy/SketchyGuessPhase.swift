import SwiftUI

/// GUESS: someone has drawn and I haven't played. Intro first (clock stopped), then the
/// drawing replays and I get 30 seconds and three guesses.
struct SketchyGuessPhase: View {
    let session: GameSession
    private let keys: SketchyKeys
    private let loaded: SketchyRound?
    private let timeline: SketchyTimeline

    @State private var timer: TurnTimer
    @State private var started: Bool
    @State private var wrong: [String]
    @State private var draft = ""
    @State private var shakes = 0
    @State private var finished = false
    @FocusState private var fieldFocused: Bool

    private static let inputID = "sketchy.guess.input"

    init(session: GameSession) {
        self.session = session
        let keys = SketchyKeys(roundID: session.round.roundID, playerID: session.context.myID)
        let loaded = SketchyRound.load(from: session.round)
        self.keys = keys
        self.loaded = loaded
        self.timeline = SketchyTimeline(strokes: loaded?.strokes ?? [])
        let defaults = UserDefaults.standard
        _timer = State(initialValue: TurnTimer(limit: SketchyGame.guessSeconds, key: keys.guessTimer))
        _started = State(initialValue: defaults.bool(forKey: keys.guessStarted))
        // Wrong guesses survive closing the chat, so three really means three.
        _wrong = State(initialValue: SketchyEntry.clean(defaults.stringArray(forKey: keys.wrongGuesses) ?? []))
    }

    private var tint: Color { SketchyStyle.tint }
    private var artist: String { session.hostName ?? "Someone" }
    private var guessesLeft: Int { max(0, SketchyGame.maxGuesses - wrong.count) }
    private var canSend: Bool { !finished && !SketchyEntry.cleanGuess(draft).isEmpty }

    var body: some View {
        ZStack {
            if loaded == nil {
                SketchyLoadFailure(onSkip: skip)
            } else if started {
                guessScreen
                    .transition(.opacity)
            } else {
                intro
                    .transition(.opacity)
            }
        }
        .onAppear {
            // Lost the race to draw: throw away any drawing I'd started for this round.
            SketchyDrawPhase.discardDraft(keys)
            if started && loaded != nil { resume() }
        }
        .onDisappear { timer.stop() }
    }

    // MARK: Intro

    private var intro: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.l) {
                GameHeader(info: SketchyGame.info, subtitle: "Today's game")
                SketchyIntroCard(
                    kicker: "guess the drawing",
                    headline: "\(artist) drew something. What is it?",
                    detail: "Watch it come to life, then you have 30 seconds and three guesses.",
                    buttonTitle: "Start guessing",
                    buttonSymbol: "play.fill",
                    action: begin
                )
                SketchyRuleList(rules: [
                    SketchyRule(symbol: "bolt.fill", text: "Faster is better: 100 points, plus 3 for every second left."),
                    SketchyRule(symbol: "text.bubble", text: "Wrong guesses get shown at the end, so make them good."),
                ])
                WaitingFooter(session: session)
            }
            .padding(HF.Space.m)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: Guessing

    private var guessScreen: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: HF.Space.m) {
                    HStack(alignment: .firstTextBaseline, spacing: HF.Space.s) {
                        Text("\(artist)'s drawing")
                            .font(HF.Typeface.display)
                            .foregroundStyle(HF.Palette.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: HF.Space.s)
                        SketchyTriesLeft(remaining: guessesLeft)
                    }
                    TurnTimerBar(timer: timer, tint: tint)
                    SketchyPlayback(timeline: timeline, autoplay: true, label: "\(artist)'s drawing")
                        .clipShape(RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous))
                    SketchyBlanks(parts: loaded?.parts ?? [])
                    if !wrong.isEmpty {
                        wrongSoFar
                    }
                    inputRow
                        .modifier(SketchyShake(animatableData: CGFloat(shakes)))
                        .id(Self.inputID)
                }
                .padding(.horizontal, HF.Space.m)
                .padding(.vertical, HF.Space.s)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: fieldFocused) { _, focused in
                guard focused else { return }
                // Let the keyboard finish sliding up, then keep the field in view (iPhone SE).
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo(Self.inputID, anchor: .bottom)
                    }
                }
            }
        }
        .sensoryFeedback(.error, trigger: shakes)
    }

    private var wrongSoFar: some View {
        HStack(alignment: .firstTextBaseline, spacing: HF.Space.s) {
            Image(systemName: "xmark")
                .font(HF.Typeface.caption)
                .foregroundStyle(HF.Palette.textMuted)
                .accessibilityHidden(true)
            Text(wrong.map { "\u{201C}\($0)\u{201D}" }.joined(separator: "   "))
                .font(SketchyStyle.quote)
                .strikethrough(true, color: HF.Palette.textMuted)
                .foregroundStyle(HF.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Already tried: " + wrong.joined(separator: ", "))
    }

    private var inputRow: some View {
        HStack(spacing: HF.Space.s) {
            TextField("Your guess", text: $draft, prompt: Text("Type a guess").foregroundColor(HF.Palette.textMuted))
                .font(HF.Typeface.body)
                .foregroundStyle(HF.Palette.textPrimary)
                .textInputAutocapitalization(.never)
                .submitLabel(.send)
                .focused($fieldFocused)
                .onSubmit { submitGuess() }
                .onChange(of: draft) { _, value in
                    if value.count > SketchyGame.maxGuessCharacters {
                        draft = String(value.prefix(SketchyGame.maxGuessCharacters))
                    }
                }
                .padding(.horizontal, HF.Space.m)
                .frame(minHeight: 52)
                .background(
                    RoundedRectangle(cornerRadius: HF.Radius.control, style: .continuous)
                        .fill(HF.Palette.surfaceRaised)
                )
                .disabled(finished)
            Button {
                submitGuess()
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(canSend ? tint : HF.Palette.surfaceRaised))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel("Send guess")
        }
    }

    // MARK: Actions

    private func begin() {
        UserDefaults.standard.set(true, forKey: keys.guessStarted)
        withAnimation(.easeInOut(duration: 0.25)) { started = true }
        resume()
    }

    private func resume() {
        guard !finished else { return }
        if wrong.count >= SketchyGame.maxGuesses {
            finish(solved: false)
            return
        }
        timer.onExpire = { expire() }
        timer.start()
    }

    private func submitGuess() {
        guard !finished, let loaded = self.loaded else { return }
        let guess = SketchyEntry.cleanGuess(draft)
        guard !guess.isEmpty else { return }
        draft = ""
        if SketchyGame.isCorrect(guess, word: loaded.word) {
            finish(solved: true)
            return
        }
        // The same wrong answer twice doesn't cost a guess.
        let normalized = AnswerNormalizer.normalize(guess)
        if !wrong.contains(where: { AnswerNormalizer.normalize($0) == normalized }) {
            wrong.append(guess)
            UserDefaults.standard.set(wrong, forKey: keys.wrongGuesses)
        }
        withAnimation(.linear(duration: 0.35)) { shakes += 1 }
        if wrong.count >= SketchyGame.maxGuesses {
            finish(solved: false)
        } else {
            fieldFocused = true
        }
    }

    /// Clock ran out: whatever is typed counts as a last guess.
    private func expire() {
        guard !finished else { return }
        let pending = SketchyEntry.cleanGuess(draft)
        if !pending.isEmpty, let loaded = self.loaded {
            if SketchyGame.isCorrect(pending, word: loaded.word) {
                finish(solved: true)
                return
            }
            if wrong.count < SketchyGame.maxGuesses { wrong.append(pending) }
        }
        finish(solved: false)
    }

    private func finish(solved: Bool) {
        guard !finished else { return }
        finished = true
        timer.stop()
        fieldFocused = false
        let elapsed = timer.elapsed
        let used = min(Int(SketchyGame.guessSeconds), max(0, Int(elapsed.rounded(.up))))
        let secondsLeft = solved ? max(0, Int(timer.remaining)) : 0
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: keys.guessStarted)
        defaults.removeObject(forKey: keys.wrongGuesses)
        TurnTimer.clear(key: keys.guessTimer)
        session.submit(
            SketchyEntry.guesser(solved: solved, seconds: used, wrong: wrong),
            score: SketchyGame.guessScore(solved: solved, secondsLeft: secondsLeft),
            elapsed: elapsed
        )
    }

    /// Damaged drawing: record a miss so the player isn't stuck and can still see the reveal.
    private func skip() {
        guard !finished else { return }
        finished = true
        timer.stop()
        session.submit(SketchyEntry.guesser(solved: false, seconds: 0, wrong: []), score: 0, elapsed: 0)
    }
}
