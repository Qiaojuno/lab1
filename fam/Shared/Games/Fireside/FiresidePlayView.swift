import SwiftUI

/// Play phase: the question, a locked peek at how many have answered, and a timed answer box.
/// The clock runs only while this screen is up (TurnTimer saves its start time on this phone).
@MainActor
struct FiresidePlayView: View {
    let session: GameSession

    @State private var timer: TurnTimer
    @State private var text = ""
    @State private var timeUp = false
    @State private var needsSkip = false
    @State private var didSubmit = false
    @FocusState private var fieldFocused: Bool

    private static let composerID = "fireside.composer"
    private static let warnAtCount = 260

    init(session: GameSession) {
        self.session = session
        _timer = State(initialValue: TurnTimer(
            limit: FiresideGame.info.turnSeconds,
            key: "\(session.round.roundID).\(session.context.myID).answer"
        ))
    }

    private var prompt: FiresidePrompt { FiresidePrompts.pick(seed: session.round.seed) }

    private var othersAnswered: Int {
        let myID = session.context.myID
        return session.round.entries.keys.filter { $0 != myID }.count
    }

    private var isLocked: Bool { timeUp || didSubmit }
    private var canShare: Bool { !isLocked && !FiresideText.sanitize(text).isEmpty }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: HF.Space.l) {
                    GameHeader(info: FiresideGame.info, subtitle: "Today's question")
                    FiresidePromptCard(prompt: prompt, isHero: true)
                    if othersAnswered > 0 {
                        FiresideLockedCard(count: othersAnswered)
                    }
                    composer
                        .id(Self.composerID)
                }
                .padding(.horizontal, HF.Space.m)
                .padding(.top, HF.Space.m)
                .padding(.bottom, HF.Space.xl)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: fieldFocused) { _, focused in
                guard focused else { return }
                // Wait for the keyboard to finish rising, then keep the timer, field and
                // Share button in view (matters on an iPhone SE in the Messages panel).
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo(Self.composerID, anchor: .bottom)
                    }
                }
            }
        }
        .onAppear { startTurn() }
        .onDisappear { pauseTurn() }
    }

    // MARK: Composer

    @ViewBuilder
    private var composer: some View {
        if needsSkip && !didSubmit {
            timeUpCard
        } else {
            VStack(alignment: .leading, spacing: HF.Space.m) {
                TurnTimerBar(timer: timer)
                answerField
                Button {
                    share()
                } label: {
                    Text("Share")
                }
                .buttonStyle(HFPrimaryButtonStyle())
                .disabled(!canShare)
                .opacity(canShare ? 1 : 0.4)
                // Some questions land hard. Skipping is quiet and always allowed.
                Button {
                    skip()
                } label: {
                    Text("Skip this one")
                        .font(HF.Typeface.caption)
                        .foregroundStyle(HF.Palette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: HF.minTap)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isLocked)
                .accessibilityHint("Skips today's question. You'll still see everyone's answers.")
            }
        }
    }

    private var answerField: some View {
        VStack(alignment: .trailing, spacing: HF.Space.s) {
            TextField(
                "",
                text: $text,
                prompt: Text("A line or two is plenty").foregroundColor(HF.Palette.textMuted),
                axis: .vertical
            )
            .font(HF.Typeface.body)
            .foregroundStyle(HF.Palette.textPrimary)
            .tint(HF.Palette.ember)
            .lineLimit(3...6)
            .textInputAutocapitalization(.sentences)
            .focused($fieldFocused)
            .disabled(isLocked)
            .padding(HF.Space.m)
            .background(
                RoundedRectangle(cornerRadius: HF.Radius.control, style: .continuous)
                    .fill(HF.Palette.surfaceRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: HF.Radius.control, style: .continuous)
                    .strokeBorder(fieldFocused ? FiresideGame.info.tint : HF.Palette.hairline, lineWidth: 1)
            )
            .accessibilityLabel("Your answer")
            .onChange(of: text) { _, newValue in
                let limited = FiresideText.limit(newValue)
                if limited != newValue { text = limited }
            }

            Text("\(text.count)/\(FiresideText.maxCharacters)")
                .font(HF.Typeface.caption)
                .monospacedDigit()
                .foregroundStyle(text.count >= Self.warnAtCount ? HF.Palette.ember : HF.Palette.textMuted)
                .accessibilityLabel("\(text.count) of \(FiresideText.maxCharacters) characters")
        }
    }

    private var timeUpCard: some View {
        HFCard {
            VStack(alignment: .leading, spacing: HF.Space.m) {
                HStack(spacing: HF.Space.s) {
                    Image(systemName: "hourglass")
                        .font(HF.Typeface.heading)
                        .foregroundStyle(HF.Palette.ember)
                        .accessibilityHidden(true)
                    Text("Time's up")
                        .font(HF.Typeface.heading)
                        .foregroundStyle(HF.Palette.textPrimary)
                }
                Text("No answer this time, and that's fine. Skipping still counts, and you'll see everyone's answers.")
                    .font(HF.Typeface.body)
                    .foregroundStyle(HF.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    skip()
                } label: {
                    Text("Skip today")
                }
                .buttonStyle(HFPrimaryButtonStyle())
            }
        }
    }

    // MARK: Turn flow

    private func startTurn() {
        guard !session.hasPlayed, !didSubmit else { return }
        timer.onExpire = { expire() }
        timer.start()
    }

    /// Leaving the screen pauses the ticking task; the saved start time keeps the clock honest.
    /// Clearing `onExpire` also breaks the timer -> closure -> view reference cycle.
    private func pauseTurn() {
        timer.stop()
        timer.onExpire = {}
    }

    private func expire() {
        guard !didSubmit, !session.hasPlayed else { return }
        fieldFocused = false
        let clean = FiresideText.sanitize(text)
        if clean.isEmpty {
            withAnimation(.easeOut(duration: 0.25)) {
                timeUp = true
                needsSkip = true
            }
        } else {
            timeUp = true
            submit(FiresideEntry(text: clean), elapsed: timer.limit)
        }
    }

    private func share() {
        let clean = FiresideText.sanitize(text)
        guard !isLocked, !clean.isEmpty else { return }
        timer.stop()
        submit(FiresideEntry(text: clean), elapsed: timer.elapsed)
    }

    /// From the time's-up card or the quiet "Skip this one" link (clock still running).
    private func skip() {
        guard !didSubmit else { return }
        timer.stop()
        submit(.skip, elapsed: timer.elapsed)
    }

    private func submit(_ entry: FiresideEntry, elapsed: TimeInterval) {
        guard !didSubmit, !session.hasPlayed else { return }
        didSubmit = true
        fieldFocused = false
        timer.onExpire = {}
        session.submit(entry, score: 0, elapsed: elapsed)
        timer.clear()
    }
}
