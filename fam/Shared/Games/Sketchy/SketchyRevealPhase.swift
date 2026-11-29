import SwiftUI

/// REVEAL: I've played (drawn or guessed). The drawing, the word, the artist's live points,
/// and everyone's guesses, me first. Wrong guesses are the conversation fuel.
struct SketchyRevealPhase: View {
    let session: GameSession
    private let loaded: SketchyRound?
    private let timeline: SketchyTimeline

    init(session: GameSession) {
        self.session = session
        let loaded = SketchyRound.load(from: session.round)
        self.loaded = loaded
        self.timeline = SketchyTimeline(strokes: loaded?.strokes ?? [])
    }

    var body: some View {
        let hostID = session.round.hostID
        let guessers = session.entries(as: SketchyEntry.self).filter {
            $0.value.role == .guesser && $0.userID != hostID
        }
        let correct = guessers.filter { $0.value.solved }.count
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.l) {
                GameHeader(info: SketchyGame.info, subtitle: "Today's drawing")
                drawingCard(correct: correct)
                guessList(guessers)
                WaitingFooter(session: session)
                LikePrompt(session: session)
            }
            .padding(HF.Space.m)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: Drawing card

    private var artistName: String {
        session.isHost ? "You" : (session.hostName ?? "The artist")
    }

    private var word: String {
        loaded?.word.capitalized ?? "Unknown"
    }

    private func drawingCard(correct: Int) -> some View {
        let points = correct * SketchyGame.pointsPerCorrectGuess
        let isMine = session.isHost
        let drawingLabel = isMine ? "Your drawing of \(word)" : "\(artistName)'s drawing of \(word)"
        return VStack(alignment: .leading, spacing: 0) {
            if loaded == nil {
                ZStack {
                    SketchyInk.paper
                    Label("Couldn't load the drawing", systemImage: "scribble")
                        .font(HF.Typeface.caption)
                        .foregroundStyle(Color.black.opacity(0.5))
                }
                .aspectRatio(1, contentMode: .fit)
            } else {
                SketchyPlayback(timeline: timeline, autoplay: false, label: drawingLabel)
            }

            VStack(alignment: .leading, spacing: HF.Space.s) {
                Text("THE WORD WAS")
                    .font(HF.Typeface.caption)
                    .tracking(1.2)
                    .foregroundStyle(HF.Palette.textMuted)
                Text(word)
                    .font(HF.Typeface.display)
                    .foregroundStyle(HF.Palette.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                HStack(alignment: .center, spacing: HF.Space.s) {
                    Image(systemName: "scribble.variable")
                        .foregroundStyle(SketchyStyle.tint)
                        .accessibilityHidden(true)
                    Text(isMine ? "Your drawing" : "Drawn by \(artistName)")
                        .font(HF.Typeface.bodyBold)
                        .foregroundStyle(HF.Palette.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: HF.Space.s)
                    HFPill(text: "+\(points)", symbol: "flame.fill", tint: HF.Palette.flame)
                        .accessibilityLabel("\(points) points")
                }
                Text(pointsLine(correct: correct, isMine: isMine))
                    .font(HF.Typeface.caption)
                    .foregroundStyle(HF.Palette.textSecondary)
                if let hostID = session.round.hostID, !isMine {
                    ReactionBar(session: session, targetID: hostID)
                        .padding(.top, HF.Space.xs)
                }
            }
            .padding(HF.Space.m)
        }
        .background(HF.Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous))
    }

    private func pointsLine(correct: Int, isMine: Bool) -> String {
        let each = SketchyGame.pointsPerCorrectGuess
        switch correct {
        case 0:
            return isMine ? "You get +\(each) for each person who guesses it." : "+\(each) to the artist for each correct guess."
        case 1:
            return "1 person guessed it, +\(each) each."
        default:
            return "\(correct) people guessed it, +\(each) each."
        }
    }

    // MARK: Guesses

    private func guessList(_ guessers: [DecodedEntry<SketchyEntry>]) -> some View {
        VStack(alignment: .leading, spacing: HF.Space.s) {
            Text("Guesses")
                .font(HF.Typeface.heading)
                .foregroundStyle(HF.Palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if guessers.isEmpty {
                HFCard {
                    Text(session.isHost
                         ? "No guesses yet. They'll land here as the family plays."
                         : "No one else has guessed yet.")
                        .font(HF.Typeface.body)
                        .foregroundStyle(HF.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(guessers, id: \.userID) { item in
                    SketchyGuessRow(session: session, item: item)
                }
            }
        }
    }
}

/// One guesser's result: outcome and time, points, their wrong guesses, and reactions.
struct SketchyGuessRow: View {
    let session: GameSession
    let item: DecodedEntry<SketchyEntry>

    var body: some View {
        let result = item.value
        let score = min(max(item.entry.score, 0), SketchyGame.maxGuessScore)
        HFCard {
            VStack(alignment: .leading, spacing: HF.Space.m) {
                HStack(alignment: .center, spacing: HF.Space.m) {
                    Image(systemName: result.solved ? "checkmark.circle.fill" : "xmark.circle")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(result.solved ? HF.Palette.success : HF.Palette.textMuted)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(HF.Typeface.bodyBold)
                            .foregroundStyle(HF.Palette.textPrimary)
                            .lineLimit(1)
                        Text(outcome(result))
                            .font(HF.Typeface.caption)
                            .foregroundStyle(HF.Palette.textSecondary)
                    }
                    Spacer(minLength: HF.Space.s)
                    Text(result.solved ? "+\(score)" : "0")
                        .font(item.isMe ? HF.Typeface.bigNumber : HF.Typeface.number)
                        .foregroundStyle(result.solved ? SketchyStyle.tint : HF.Palette.textMuted)
                        .monospacedDigit()
                }
                .accessibilityElement(children: .combine)

                if !result.wrong.isEmpty {
                    VStack(alignment: .leading, spacing: HF.Space.xs) {
                        Text(result.solved ? "ALSO TRIED" : "GUESSED")
                            .font(HF.Typeface.caption)
                            .tracking(1.2)
                            .foregroundStyle(HF.Palette.textMuted)
                        Text(result.wrong.map { "\u{201C}\($0)\u{201D}" }.joined(separator: "   "))
                            .font(SketchyStyle.quote)
                            .foregroundStyle(HF.Palette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }

                if !item.isMe {
                    ReactionBar(session: session, targetID: item.userID)
                }
            }
        }
    }

    private func outcome(_ result: SketchyEntry) -> String {
        if result.solved { return "Got it in \(max(result.seconds, 1))s" }
        if result.wrong.count >= SketchyGame.maxGuesses { return "Out of guesses" }
        if result.seconds == 0 && result.wrong.isEmpty { return "Skipped" }
        return "Ran out of time"
    }
}
