import SwiftUI

/// Sketchy's entry point. Picks the phase from the shared round:
/// - DRAW: nobody has drawn yet and I haven't played, so I'm the artist.
/// - GUESS: there's a drawing and I haven't played.
/// - REVEAL: I've played (or I'm the artist).
struct SketchyView: View {
    let session: GameSession

    private enum Phase {
        case draw, guess, reveal
    }

    private var phase: Phase {
        if session.hasPlayed || session.isHost { return .reveal }
        // Someone else already drew (two people opened at once): I guess, even mid-draw.
        if session.round.hostID != nil || session.round.hostData != nil { return .guess }
        return .draw
    }

    var body: some View {
        ZStack {
            HF.Palette.background
                .ignoresSafeArea()
            switch phase {
            case .draw:
                SketchyDrawPhase(session: session)
                    .transition(.opacity)
            case .guess:
                SketchyGuessPhase(session: session)
                    .transition(.opacity)
            case .reveal:
                SketchyRevealPhase(session: session)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: phase)
        .environment(\.colorScheme, .dark)
        .tint(SketchyStyle.tint)
    }
}

#if DEBUG
#Preview("Draw") {
    SketchyView(session: SketchyPreviewData.drawSession())
}

#Preview("Guess") {
    SketchyView(session: SketchyPreviewData.guessSession())
}

#Preview("Reveal") {
    SketchyView(session: SketchyPreviewData.revealSession())
}

#Preview("Reveal, as the artist") {
    SketchyView(session: SketchyPreviewData.artistRevealSession())
}
#endif
