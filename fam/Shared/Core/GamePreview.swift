import SwiftUI

/// A looping mini-preview of a game for the menu tiles, like a replayable GIF.
/// Drawn live with Canvas, so it needs no video assets; holds a finished frame when
/// Reduce Motion is on. Every loop is 3 seconds long.
struct GamePreview: View {
    let id: GameID
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            // 2.7 s into the loop is a finished frame for every game.
            let t = reduceMotion ? 2.7 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(tint))
                switch id {
                case .firewords: GamePreviewArt.firewords(context, size: size, t: t)
                case .deepCuts: GamePreviewArt.deepCuts(context, size: size, t: t)
                case .sketchy: GamePreviewArt.sketchy(context, size: size, t: t)
                case .fireside: GamePreviewArt.fireside(context, size: size, t: t)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

enum GamePreviewArt {
    static let ink = Color(white: 0.1)
    static let line: CGFloat = 2.5

    /// 0..<1 through a 3-second loop.
    static func cycle(_ t: Double, period: Double = 3) -> Double {
        let x = t.truncatingRemainder(dividingBy: period) / period
        return x < 0 ? x + 1 : x
    }

    static func frac(_ x: Double) -> Double { x - x.rounded(.down) }

    /// Rows of tiles turning over, left to right, then holding the solved board.
    static func firewords(_ c: GraphicsContext, size: CGSize, t: Double) {
        let phase = cycle(t)
        let marks: [[Int]] = [[0, 0, 1, 0, 0], [2, 0, 1, 0, 1], [2, 2, 2, 2, 2]]   // 0 grey, 1 yellow, 2 green
        let colors: [Color] = [Color(white: 0.72), HF.Palette.warning, HF.Palette.success]
        let side = min(size.width, size.height)
        let gap = side * 0.03
        let tile = (side * 0.84 - gap * 4) / 5
        let x0 = (size.width - (tile * 5 + gap * 4)) / 2
        let y0 = (size.height - (tile * 3 + gap * 2)) / 2
        for r in 0..<3 {
            for i in 0..<5 {
                let revealed = phase * 20 > Double(r * 5 + i)   // all turned by 70% of the loop
                let rect = CGRect(x: x0 + CGFloat(i) * (tile + gap), y: y0 + CGFloat(r) * (tile + gap),
                                  width: tile, height: tile)
                let path = Path(roundedRect: rect, cornerRadius: tile * 0.18)
                c.fill(path, with: .color(revealed ? colors[marks[r][i]] : .white))
                c.stroke(path, with: .color(ink), lineWidth: line)
            }
        }
    }

    /// A diver sinking through the water column while bubbles rise.
    static func deepCuts(_ c: GraphicsContext, size: CGSize, t: Double) {
        let water = Gradient(colors: [Color(red: 0.74, green: 0.94, blue: 1.0),
                                      Color(red: 0.17, green: 0.60, blue: 0.77),
                                      Color(red: 0.04, green: 0.16, blue: 0.29)])
        c.fill(Path(CGRect(origin: .zero, size: size)),
               with: .linearGradient(water, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        for k in 0..<3 {
            let f = frac(t * 0.35 + Double(k) / 3)
            let d = size.width * 0.06
            let rect = CGRect(x: size.width * (0.68 + 0.09 * CGFloat(k)), y: size.height * CGFloat(1 - f), width: d, height: d)
            c.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.9)), lineWidth: 1.5)
        }
        let p = cycle(t)
        let sunk = p < 0.8 ? p / 0.8 : 1
        let eased = 1 - (1 - sunk) * (1 - sunk)
        let r = size.width * 0.1
        let cy = size.height * CGFloat(0.16 + 0.64 * eased)
        let diver = Path(ellipseIn: CGRect(x: size.width * 0.4 - r, y: cy - r, width: r * 2, height: r * 2))
        c.fill(diver, with: .color(HF.Palette.ember))
        c.stroke(diver, with: .color(ink), lineWidth: line)
    }

    /// A house being sketched on paper, pen tip riding the line.
    static func sketchy(_ c: GraphicsContext, size: CGSize, t: Double) {
        let paper = CGRect(x: size.width * 0.12, y: size.height * 0.12, width: size.width * 0.76, height: size.height * 0.76)
        let sheet = Path(roundedRect: paper, cornerRadius: 6)
        c.fill(sheet, with: .color(Color(red: 1, green: 0.98, blue: 0.94)))
        c.stroke(sheet, with: .color(ink), lineWidth: line)

        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: paper.minX + paper.width * x, y: paper.minY + paper.height * y)
        }
        var house = Path()
        house.move(to: pt(0.2, 0.85))
        house.addLine(to: pt(0.2, 0.5))
        house.addLine(to: pt(0.5, 0.22))
        house.addLine(to: pt(0.8, 0.5))
        house.addLine(to: pt(0.8, 0.85))
        house.addLine(to: pt(0.2, 0.85))
        house.move(to: pt(0.42, 0.85))
        house.addLine(to: pt(0.42, 0.64))
        house.addLine(to: pt(0.58, 0.64))
        house.addLine(to: pt(0.58, 0.85))

        let progress = min(1, cycle(t) / 0.75)
        let drawn = house.trimmedPath(from: 0, to: CGFloat(progress))
        c.stroke(drawn, with: .color(ink), style: StrokeStyle(lineWidth: line + 0.5, lineCap: .round, lineJoin: .round))
        if progress < 1, let tip = drawn.currentPoint {
            let nib = Path(ellipseIn: CGRect(x: tip.x - 4, y: tip.y - 4, width: 8, height: 8))
            c.fill(nib, with: .color(HF.Palette.ember))
        }
    }

    /// Answer bubbles popping in one after another.
    static func fireside(_ c: GraphicsContext, size: CGSize, t: Double) {
        let phase = cycle(t)
        let rows: [(start: Double, left: Bool, width: CGFloat)] = [(0.05, true, 0.62), (0.3, false, 0.5), (0.55, true, 0.7)]
        for (i, row) in rows.enumerated() where phase >= row.start {
            let w = size.width * row.width
            let h = size.height * 0.2
            let x = row.left ? size.width * 0.1 : size.width * 0.9 - w
            let y = size.height * (0.12 + 0.27 * CGFloat(i))
            let bubble = Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: h * 0.4)
            c.fill(bubble, with: .color(row.left ? .white : HF.Palette.flame))
            c.stroke(bubble, with: .color(ink), lineWidth: line)
            var text = Path()
            text.move(to: CGPoint(x: x + h * 0.4, y: y + h * 0.5))
            text.addLine(to: CGPoint(x: x + w - h * 0.4, y: y + h * 0.5))
            c.stroke(text, with: .color(ink.opacity(0.35)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }
}
