#if DEBUG
import SwiftUI

/// Mock rounds for Sketchy's #Previews. The drawing goes through the real encoder,
/// so the previews also exercise SketchyCodec and SketchySecret end to end.
@MainActor
enum SketchyPreviewData {
    static let word = "house"

    static func drawSession() -> GameSession {
        GameSession.preview(.sketchy, participants: 4)
    }

    /// Mum drew; I'm about to guess.
    static func guessSession() -> GameSession {
        let session = GameSession.preview(
            .sketchy,
            participants: 4,
            entries: ["mum": PlayerEntry.mock("Mum", SketchyEntry.drawer, elapsed: 52)],
            hostID: "mum"
        )
        session.round.hostData = setupData(roundID: session.round.roundID)
        return session
    }

    /// I guessed it in 7 seconds; Dad ran out of guesses; one person still to play.
    static func revealSession() -> GameSession {
        let entries: [String: PlayerEntry] = [
            "mum": PlayerEntry.mock("Mum", SketchyEntry.drawer, elapsed: 52),
            "me": PlayerEntry.mock(
                "Nicholas",
                SketchyEntry.guesser(solved: true, seconds: 7, wrong: ["barn"]),
                score: SketchyGame.guessScore(solved: true, secondsLeft: 23),
                elapsed: 6.4
            ),
            "dad": PlayerEntry.mock(
                "Dad",
                SketchyEntry.guesser(solved: false, seconds: 21, wrong: ["birdhouse", "a sad toaster", "garage"]),
                score: 0,
                elapsed: 21
            ),
        ]
        let session = GameSession.preview(.sketchy, participants: 4, entries: entries, hostID: "mum")
        session.round.hostData = setupData(roundID: session.round.roundID)
        session.round.reactions = [
            "mum": ["dad": .love],
            "dad": ["mum": .laugh],
        ]
        return session
    }

    /// I drew; Gran got it, my brother didn't.
    static func artistRevealSession() -> GameSession {
        let entries: [String: PlayerEntry] = [
            "me": PlayerEntry.mock("Nicholas", SketchyEntry.drawer, elapsed: 48),
            "gran": PlayerEntry.mock(
                "Gran",
                SketchyEntry.guesser(solved: true, seconds: 12, wrong: []),
                score: SketchyGame.guessScore(solved: true, secondsLeft: 18),
                elapsed: 11.2
            ),
            "sam": PlayerEntry.mock(
                "Sam",
                SketchyEntry.guesser(solved: false, seconds: 30, wrong: ["dog kennel", "tent"]),
                score: 0,
                elapsed: 30
            ),
        ]
        let session = GameSession.preview(.sketchy, participants: 3, entries: entries, hostID: "me")
        session.round.hostData = setupData(roundID: session.round.roundID)
        session.round.reactions = ["sam": ["gran": .laugh]]
        return session
    }

    // MARK: Mock drawing

    static func setupData(roundID: String) -> Data? {
        guard let drawing = SketchyCodec.encode(houseStrokes()),
              let sealed = SketchySecret.seal(word, roundID: roundID) else { return nil }
        let setup = SketchySetup(v: SketchySetup.version, w: sealed, n: SketchyWords.parts(of: word), d: drawing)
        return try? JSONEncoder().encode(setup)
    }

    /// A little house with a sun: ground, walls, roof, door, window.
    static func houseStrokes() -> [SketchyStroke] {
        [
            SketchyStroke(ink: 3, size: 1, points: polyline([p(0.06, 0.86), p(0.50, 0.87), p(0.94, 0.85)])),
            SketchyStroke(ink: 0, size: 0, points: polyline([p(0.24, 0.86), p(0.24, 0.50), p(0.64, 0.50), p(0.64, 0.86)])),
            SketchyStroke(ink: 1, size: 1, points: polyline([p(0.19, 0.52), p(0.44, 0.27), p(0.69, 0.52)])),
            SketchyStroke(ink: 5, size: 1, points: polyline([p(0.38, 0.86), p(0.38, 0.69), p(0.48, 0.69), p(0.48, 0.86)])),
            SketchyStroke(ink: 4, size: 0, points: polyline([p(0.52, 0.58), p(0.60, 0.58), p(0.60, 0.66), p(0.52, 0.66), p(0.52, 0.58)])),
            SketchyStroke(ink: 2, size: 1, points: circle(center: p(0.80, 0.18), radius: 0.07)),
            SketchyStroke(ink: 2, size: 0, points: polyline([p(0.80, 0.05), p(0.80, 0.08)])),
            SketchyStroke(ink: 2, size: 0, points: polyline([p(0.93, 0.18), p(0.90, 0.18)])),
            SketchyStroke(ink: 2, size: 0, points: polyline([p(0.67, 0.18), p(0.70, 0.18)])),
            SketchyStroke(ink: 0, size: 0, points: [p(0.455, 0.78)]),
        ]
    }

    private static func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x, y: y)
    }

    /// Straight segments sampled the way a finger would produce them.
    private static func polyline(_ corners: [CGPoint]) -> [CGPoint] {
        var out: [CGPoint] = []
        for index in stride(from: 1, to: corners.count, by: 1) {
            let a = corners[index - 1]
            let b = corners[index]
            for step in 0..<12 {
                let t = CGFloat(step) / 12
                out.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
        if let last = corners.last { out.append(last) }
        return out
    }

    private static func circle(center: CGPoint, radius: CGFloat) -> [CGPoint] {
        var out: [CGPoint] = []
        for step in 0...40 {
            let angle = Double(step) / 40 * 2 * Double.pi
            out.append(CGPoint(x: center.x + radius * CGFloat(cos(angle)),
                               y: center.y + radius * CGFloat(sin(angle))))
        }
        return out
    }
}
#endif
