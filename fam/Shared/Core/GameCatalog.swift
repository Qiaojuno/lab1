import SwiftUI

/// The one place that knows about every game. Adding a game = a GameID case + two lines here.
@MainActor
enum GameCatalog {
    static func info(_ id: GameID) -> GameInfo {
        switch id {
        case .firewords: return FirewordsGame.info
        case .deepCuts: return DeepCutsGame.info
        case .sketchy: return SketchyGame.info
        case .fireside: return FiresideGame.info
        }
    }

    static var all: [GameInfo] { GameID.allCases.map { info($0) } }
}

/// Shows the right game for a round. Used by both the chat extension and the app.
struct GameScreen: View {
    let session: GameSession

    var body: some View {
        Group {
            switch session.round.gameID {
            case .firewords: FirewordsView(session: session)
            case .deepCuts: DeepCutsView(session: session)
            case .sketchy: SketchyView(session: session)
            case .fireside: FiresideView(session: session)
            }
        }
        .background(HF.Palette.background)
        .preferredColorScheme(.dark)
    }
}
