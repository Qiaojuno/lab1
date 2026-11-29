import SwiftUI

// MARK: - Rendering

enum SketchyRender {
    static func draw(_ stroke: SketchyStroke, in context: GraphicsContext, side: CGFloat) {
        guard let first = stroke.points.first else { return }
        let width = SketchyInk.lineWidth(ink: stroke.ink, size: stroke.size, side: side)
        let color = SketchyInk.color(stroke.ink)
        if stroke.points.count == 1 {
            let center = CGPoint(x: first.x * side, y: first.y * side)
            let dot = CGRect(x: center.x - width / 2, y: center.y - width / 2, width: width, height: width)
            context.fill(Path(ellipseIn: dot), with: .color(color))
            return
        }
        context.stroke(
            path(for: stroke.points, side: side),
            with: .color(color),
            style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        )
    }

    /// Smooths the polyline with quadratic curves through segment midpoints.
    static func path(for points: [CGPoint], side: CGFloat) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }
        let scaled = points.map { CGPoint(x: $0.x * side, y: $0.y * side) }
        path.move(to: scaled[0])
        if scaled.count == 2 {
            path.addLine(to: scaled[1])
            return path
        }
        for index in 1..<(scaled.count - 1) {
            let control = scaled[index]
            let next = scaled[index + 1]
            let mid = CGPoint(x: (control.x + next.x) / 2, y: (control.y + next.y) / 2)
            path.addQuadCurve(to: mid, control: control)
        }
        path.addLine(to: scaled[scaled.count - 1])
        return path
    }

    /// The "pen" riding the line during playback.
    static func drawPenTip(at point: CGPoint, for stroke: SketchyStroke, in context: GraphicsContext, side: CGFloat) {
        let width = SketchyInk.lineWidth(ink: stroke.ink, size: stroke.size, side: side)
        let radius = max(width / 2 + 3, 6)
        let center = CGPoint(x: point.x * side, y: point.y * side)
        let halo = CGRect(x: center.x - radius - 3, y: center.y - radius - 3,
                          width: (radius + 3) * 2, height: (radius + 3) * 2)
        let nib = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: halo), with: .color(Color.black.opacity(0.12)))
        context.fill(Path(ellipseIn: nib), with: .color(SketchyInk.color(stroke.ink)))
        context.stroke(Path(ellipseIn: nib), with: .color(Color.white.opacity(0.9)), lineWidth: 1.5)
    }
}

/// Static layer of finished strokes. Equatable so SwiftUI skips redrawing it while a new
/// line is being drawn on top.
struct SketchyStrokeLayer: View, Equatable {
    let strokes: [SketchyStroke]

    var body: some View {
        Canvas { context, size in
            for stroke in strokes {
                SketchyRender.draw(stroke, in: context, side: size.width)
            }
        }
    }
}

// MARK: - Drawing pad (DRAW phase)

/// Square paper you draw on with one finger. The parent owns the strokes; this view only
/// grows `active` and asks the parent to commit it.
struct SketchyPad: View {
    let strokes: [SketchyStroke]
    @Binding var active: SketchyStroke?
    let ink: Int
    let size: Int
    let canStartStroke: Bool
    let onCommit: () -> Void

    @State private var dragOrigin: CGPoint? = nil

    /// Ignore finger jitter smaller than this (points on screen).
    private static let minStep: CGFloat = 1.5
    /// Very long strokes are split so each stays cheap to simplify and encode.
    static let maxPointsPerStroke = 1_200

    var body: some View {
        GeometryReader { proxy in
            let side = max(proxy.size.width, 1)
            ZStack {
                SketchyInk.paper
                SketchyStrokeLayer(strokes: strokes).equatable()
                if let current = active {
                    SketchyStrokeLayer(strokes: [current])
                }
            }
            .contentShape(Rectangle())
            .gesture(drawGesture(side: side))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Drawing canvas")
        .accessibilityHint("Draw with one finger")
        .accessibilityAddTraits(.allowsDirectInteraction)
    }

    private func drawGesture(side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                let point = CGPoint(x: min(max(value.location.x / side, 0), 1),
                                    y: min(max(value.location.y / side, 0), 1))
                // A new touch, or a gesture the system cancelled without onEnded: start fresh
                // instead of joining the old line to this one.
                if dragOrigin != value.startLocation {
                    if active != nil { onCommit() }
                    dragOrigin = value.startLocation
                    if canStartStroke {
                        active = SketchyStroke(ink: ink, size: size, points: [point])
                    }
                    return
                }
                guard var stroke = active, let last = stroke.points.last else { return }
                let dx = (point.x - last.x) * side
                let dy = (point.y - last.y) * side
                guard dx * dx + dy * dy >= Self.minStep * Self.minStep else { return }
                stroke.points.append(point)
                active = stroke
                if stroke.points.count >= Self.maxPointsPerStroke {
                    onCommit()
                    if canStartStroke {
                        active = SketchyStroke(ink: ink, size: size, points: [point])
                    }
                }
            }
            .onEnded { _ in
                onCommit()
                dragOrigin = nil
            }
    }
}

// MARK: - Playback (GUESS and REVEAL)

/// Precomputed stroke lengths so playback moves at an even pen speed.
struct SketchyTimeline {
    let strokes: [SketchyStroke]
    let duration: TimeInterval
    private let starts: [Double]
    private let marks: [[Double]]
    private let total: Double

    /// A short beat between strokes, in unit-square lengths.
    private static let pauseBetweenStrokes = 0.05

    var isEmpty: Bool { strokes.isEmpty }

    init(strokes: [SketchyStroke], duration: TimeInterval = 5) {
        var starts: [Double] = []
        var marks: [[Double]] = []
        var cursor = 0.0
        for stroke in strokes {
            starts.append(cursor)
            var running = 0.0
            var strokeMarks: [Double] = []
            strokeMarks.reserveCapacity(stroke.points.count)
            for index in stroke.points.indices {
                if index > 0 {
                    let a = stroke.points[index - 1]
                    let b = stroke.points[index]
                    let dx = Double(b.x - a.x)
                    let dy = Double(b.y - a.y)
                    running += (dx * dx + dy * dy).squareRoot()
                }
                strokeMarks.append(running)
            }
            marks.append(strokeMarks)
            cursor += running + Self.pauseBetweenStrokes
        }
        self.strokes = strokes
        self.duration = duration
        self.starts = starts
        self.marks = marks
        self.total = cursor
    }

    func progress(at date: Date, since start: Date?) -> Double {
        guard let start, duration > 0 else { return 1 }
        return min(1, max(0, date.timeIntervalSince(start) / duration))
    }

    func draw(in context: GraphicsContext, side: CGFloat, progress: Double) {
        guard progress < 1, total > 0 else {
            for stroke in strokes {
                SketchyRender.draw(stroke, in: context, side: side)
            }
            return
        }
        let target = max(0, progress) * total
        for index in strokes.indices {
            let stroke = strokes[index]
            let strokeMarks = marks[index]
            let start = starts[index]
            let length = strokeMarks.last ?? 0
            if target >= start + length {
                SketchyRender.draw(stroke, in: context, side: side)
                continue
            }
            guard target > start, let first = stroke.points.first else { return }
            let along = target - start
            var visible: [CGPoint] = [first]
            var next = 1
            while next < stroke.points.count && next < strokeMarks.count && strokeMarks[next] <= along {
                visible.append(stroke.points[next])
                next += 1
            }
            if next < stroke.points.count && next < strokeMarks.count {
                let from = strokeMarks[next - 1]
                let span = strokeMarks[next] - from
                let t = CGFloat(span > 0 ? (along - from) / span : 0)
                let a = stroke.points[next - 1]
                let b = stroke.points[next]
                visible.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
            let piece = SketchyStroke(ink: stroke.ink, size: stroke.size, points: visible)
            SketchyRender.draw(piece, in: context, side: side)
            if let tip = visible.last {
                SketchyRender.drawPenTip(at: tip, for: stroke, in: context, side: side)
            }
            return
        }
    }
}

/// Paper square that can replay a drawing stroke by stroke. The signature moment of the
/// guessing turn: you watch the picture appear the way it was drawn.
struct SketchyPlayback: View {
    let timeline: SketchyTimeline
    var autoplay: Bool = false
    var label: String = "Drawing"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date? = nil
    @State private var playing = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            SketchyInk.paper
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !playing)) { context in
                let progress = playing ? timeline.progress(at: context.date, since: start) : 1
                Canvas { graphics, size in
                    timeline.draw(in: graphics, side: size.width, progress: progress)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isImage)

            if timeline.isEmpty {
                Text("Nothing was drawn this time.")
                    .font(HF.Typeface.caption)
                    .foregroundStyle(Color.black.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !playing {
                Button(action: play) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .frame(width: HF.minTap, height: HF.minTap)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(HF.Space.xs)
                .accessibilityLabel("Replay drawing")
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .task(id: start) {
            guard start != nil else { return }
            let nanoseconds = UInt64(max(0, timeline.duration) * 1_000_000_000) + 150_000_000
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            playing = false
        }
        .onAppear {
            if autoplay && !reduceMotion && start == nil && !timeline.isEmpty {
                play()
            }
        }
    }

    private func play() {
        start = Date()
        playing = true
    }
}

/// Side-to-side nudge for a wrong guess.
struct SketchyShake: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let offset = 8 * sin(Double(animatableData) * Double.pi * 4)
        return ProjectionTransform(CGAffineTransform(translationX: CGFloat(offset), y: 0))
    }
}
