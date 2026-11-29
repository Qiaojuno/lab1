import SwiftUI

/// Entry point for Fireside. Play phase until I've answered (or skipped), then the reveal.
@MainActor
struct FiresideView: View {
    let session: GameSession

    var body: some View {
        ZStack {
            HF.Palette.background.ignoresSafeArea()
            Group {
                if session.hasPlayed {
                    FiresideRevealView(session: session)
                        .transition(.opacity)
                } else {
                    FiresidePlayView(session: session)
                        .transition(.opacity)
                }
            }
            // A different bubble (round) gets fresh timer, draft and "New" state.
            .id(session.round.roundID)
        }
        .animation(.easeInOut(duration: 0.25), value: session.hasPlayed)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Previews

#if DEBUG
@MainActor
enum FiresidePreviewData {
    /// Two others have answered; I haven't. Clears the saved turn start so the clock restarts.
    static func playSession() -> GameSession {
        let session = GameSession.preview(.fireside, participants: 4, entries: [
            "mum": PlayerEntry.mock("Mum", FiresideEntry(
                text: "A 1989 Nissan Micra. The passenger door only opened from the inside, so your dad climbed in through the window for two years."
            ), elapsed: 24),
            "dad": PlayerEntry.mock("Dad", FiresideEntry(
                text: "Ford Escort. No reverse gear. I parked on hills and planned every journey like a heist."
            ), elapsed: 29),
        ])
        UserDefaults.standard.removeObject(
            forKey: "hf.turn.\(session.round.roundID).\(session.context.myID).answer"
        )
        return session
    }

    /// Me, Mum (answered) and Dad (skipped), with a couple of reactions.
    static func revealSession() -> GameSession {
        let session = GameSession.preview(.fireside, participants: 4, entries: [
            "me": PlayerEntry.mock("Nicholas", FiresideEntry(
                text: "Technically your old Corolla. The radio only got one station, and it was the traffic report."
            ), elapsed: 21),
            "mum": PlayerEntry.mock("Mum", FiresideEntry(
                text: "A 1989 Nissan Micra. The passenger door only opened from the inside, so your dad climbed in through the window for two years."
            ), elapsed: 24),
            "dad": PlayerEntry.mock("Dad", FiresideEntry.skip, elapsed: 30),
        ])
        session.round.reactions = [
            "me": ["mum": .tellMeMore, "dad": .laugh],
            "mum": ["me": .love],
        ]
        FiresideSeenStore.forget(roundID: session.round.roundID)
        return session
    }
}

#Preview("Fireside · play") {
    FiresideView(session: FiresidePreviewData.playSession())
}

#Preview("Fireside · reveal") {
    FiresideView(session: FiresidePreviewData.revealSession())
}
#endif
