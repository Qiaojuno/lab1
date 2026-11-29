import Foundation
import SwiftUI

// MARK: - Strokes and ink

/// One continuous line. Points are normalised to the unit square (0...1), so a drawing made
/// on an iPhone SE looks the same on a Pro Max.
struct SketchyStroke: Equatable {
    var ink: Int            // SketchyInk index; SketchyInk.eraser paints with the paper colour
    var size: Int           // 0 = fine, 1 = bold
    var points: [CGPoint]
}

/// Six inks that read clearly on warm sketchbook paper, plus an eraser.
/// The index order is part of the wire format: never reorder, only append.
enum SketchyInk {
    static let paper = Color(red: 0.965, green: 0.945, blue: 0.910)        // #F6F1E8

    static let colors: [Color] = [
        Color(red: 0.12, green: 0.11, blue: 0.10),      // charcoal  #1F1C1A
        Color(red: 0.88, green: 0.25, blue: 0.18),      // tomato    #E0402E
        Color(red: 0.96, green: 0.67, blue: 0.05),      // sunflower #F5AB0D
        Color(red: 0.20, green: 0.60, blue: 0.30),      // leaf      #33994D
        Color(red: 0.17, green: 0.42, blue: 0.84),      // sky       #2B6BD6
        Color(red: 0.55, green: 0.36, blue: 0.22),      // cocoa     #8C5C38
    ]

    static let names: [String] = ["Charcoal", "Red", "Yellow", "Green", "Blue", "Brown"]

    /// Index 6 on the wire.
    static var eraser: Int { colors.count }

    static func color(_ ink: Int) -> Color {
        (0..<colors.count).contains(ink) ? colors[ink] : paper
    }

    static func name(_ ink: Int) -> String {
        (0..<names.count).contains(ink) ? names[ink] : "Eraser"
    }

    /// Widths scale with the canvas so every phone sees the same proportions.
    static func lineWidth(ink: Int, size: Int, side: CGFloat) -> CGFloat {
        let fraction: CGFloat
        if ink == eraser {
            fraction = size == 0 ? 0.05 : 0.11
        } else {
            fraction = size == 0 ? 0.022 : 0.04
        }
        return max(1, side * fraction)
    }
}

// MARK: - Codec

/// Packs a drawing small enough to ride inside an iMessage URL, and unpacks drawings from
/// other phones defensively (they are untrusted input).
///
/// Wire format (before zlib):
///   "S" (0x53), version 1, stroke count (UInt16 BE)
///   per stroke: style byte (ink in low nibble, size in high nibble), point count (UInt16 BE),
///               first point (x, y as UInt8 on a 0-255 grid),
///               then per point either (dx, dy) as Int8, or 0x80 followed by absolute (x, y)
///               when a jump doesn't fit in -127...127.
enum SketchyCodec {
    static let byteBudget = 6_000
    static let maxCompressedInput = 8_192
    static let maxRawBytes = 64_000
    static let maxStrokes = 400
    static let maxPointsPerStroke = 1_500
    static let maxTotalPoints = 8_000

    private static let magic: UInt8 = 0x53
    private static let formatVersion: UInt8 = 1
    private static let escape: UInt8 = 0x80
    /// Ramer–Douglas–Peucker tolerance in grid units (1 unit ≈ 1.4pt on a 343pt canvas, and
    /// the finest brush is ~5.5pt, so 1.0 is visually lossless). Escalates only for heavy ink.
    private static let epsilons: [Double] = [1.0, 1.5, 2.2, 3.2, 4.5, 6.5, 9.0]

    private struct GridPoint: Equatable {
        var x: Int
        var y: Int
    }

    private struct Packed {
        var bytes: [UInt8]
        var truncated: Bool
    }

    // MARK: Encode

    /// Compressed drawing, at most `byteBudget` bytes. Simplifies harder until it fits;
    /// only as a last resort drops the final strokes. `nil` only if compression itself fails.
    static func encode(_ strokes: [SketchyStroke]) -> Data? {
        for epsilon in epsilons {
            let packed = pack(strokes, epsilon: epsilon)
            guard let compressed = deflate(packed.bytes) else { return nil }
            if compressed.count <= byteBudget && !packed.truncated { return compressed }
        }
        let coarsest = epsilons.last ?? 6
        var kept = Array(strokes.prefix(maxStrokes))
        while true {
            let packed = pack(kept, epsilon: coarsest)
            guard let compressed = deflate(packed.bytes) else { return nil }
            if compressed.count <= byteBudget { return compressed }
            if kept.isEmpty { return nil }
            kept.removeLast(max(1, kept.count / 10))
        }
    }

    private static func pack(_ strokes: [SketchyStroke], epsilon: Double) -> Packed {
        var body: [UInt8] = []
        body.reserveCapacity(4_096)
        var strokeCount = 0
        var totalPoints = 0
        var truncated = false

        for stroke in strokes {
            let grid = quantize(stroke.points)
            if grid.isEmpty { continue }
            var points = simplify(grid, epsilon: epsilon)
            if points.count > maxPointsPerStroke {
                points = thin(points, to: maxPointsPerStroke)
            }
            if strokeCount >= maxStrokes || totalPoints + points.count > maxTotalPoints {
                truncated = true
                break
            }
            strokeCount += 1
            totalPoints += points.count

            let ink = UInt8(min(max(stroke.ink, 0), SketchyInk.eraser))
            let size = UInt8(min(max(stroke.size, 0), 1))
            body.append(ink | (size << 4))
            body.append(UInt8((points.count >> 8) & 0xFF))
            body.append(UInt8(points.count & 0xFF))

            var previous = points[0]
            body.append(UInt8(previous.x))
            body.append(UInt8(previous.y))
            for point in points.dropFirst() {
                let dx = point.x - previous.x
                let dy = point.y - previous.y
                if abs(dx) <= 127 && abs(dy) <= 127 {
                    body.append(UInt8(bitPattern: Int8(dx)))
                    body.append(UInt8(bitPattern: Int8(dy)))
                } else {
                    body.append(escape)
                    body.append(UInt8(point.x))
                    body.append(UInt8(point.y))
                }
                previous = point
            }
        }

        var bytes: [UInt8] = [magic, formatVersion, UInt8((strokeCount >> 8) & 0xFF), UInt8(strokeCount & 0xFF)]
        bytes.append(contentsOf: body)
        return Packed(bytes: bytes, truncated: truncated)
    }

    /// Unit square -> 0...255 grid, dropping repeats and anything non-finite.
    private static func quantize(_ points: [CGPoint]) -> [GridPoint] {
        var out: [GridPoint] = []
        out.reserveCapacity(points.count)
        for point in points {
            guard point.x.isFinite, point.y.isFinite else { continue }
            let grid = GridPoint(x: gridValue(point.x), y: gridValue(point.y))
            if out.last != grid { out.append(grid) }
        }
        return out
    }

    private static func gridValue(_ value: CGFloat) -> Int {
        let clamped = Double(min(max(value, 0), 1))
        return min(255, max(0, Int((clamped * 255).rounded())))
    }

    /// Ramer–Douglas–Peucker, iterative so long strokes can't blow the stack.
    private static func simplify(_ points: [GridPoint], epsilon: Double) -> [GridPoint] {
        guard points.count > 2 else { return points }
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true
        var stack: [(Int, Int)] = [(0, points.count - 1)]
        while let span = stack.popLast() {
            let first = span.0
            let last = span.1
            guard last > first + 1 else { continue }
            var farthest = first
            var maxDistance = 0.0
            for index in (first + 1)..<last {
                let distance = segmentDistance(points[index], points[first], points[last])
                if distance > maxDistance {
                    maxDistance = distance
                    farthest = index
                }
            }
            if maxDistance > epsilon {
                keep[farthest] = true
                stack.append((first, farthest))
                stack.append((farthest, last))
            }
        }
        var out: [GridPoint] = []
        for index in points.indices where keep[index] {
            out.append(points[index])
        }
        return out
    }

    private static func segmentDistance(_ p: GridPoint, _ a: GridPoint, _ b: GridPoint) -> Double {
        let px = Double(p.x)
        let py = Double(p.y)
        let ax = Double(a.x)
        let ay = Double(a.y)
        let dx = Double(b.x - a.x)
        let dy = Double(b.y - a.y)
        let lengthSquared = dx * dx + dy * dy
        var t = 0.0
        if lengthSquared > 0 {
            t = ((px - ax) * dx + (py - ay) * dy) / lengthSquared
            t = min(1, max(0, t))
        }
        let ex = px - (ax + t * dx)
        let ey = py - (ay + t * dy)
        return (ex * ex + ey * ey).squareRoot()
    }

    /// Even down-sampling for strokes that are still too long after simplifying.
    private static func thin(_ points: [GridPoint], to limit: Int) -> [GridPoint] {
        guard points.count > limit, limit >= 2 else { return points }
        let step = Double(points.count - 1) / Double(limit - 1)
        var out: [GridPoint] = []
        out.reserveCapacity(limit)
        for index in 0..<limit {
            let source = min(points.count - 1, Int((Double(index) * step).rounded()))
            out.append(points[source])
        }
        return out
    }

    private static func deflate(_ bytes: [UInt8]) -> Data? {
        do {
            return try (Data(bytes) as NSData).compressed(using: .zlib) as Data
        } catch {
            return nil
        }
    }

    // MARK: Decode

    /// Reverses `encode` exactly. Returns nil for anything malformed: wrong header, counts over
    /// the caps, points off the grid, truncated or trailing bytes, or failed decompression.
    static func decode(_ data: Data) -> [SketchyStroke]? {
        guard !data.isEmpty, data.count <= maxCompressedInput else { return nil }
        let raw: Data
        do {
            raw = try (data as NSData).decompressed(using: .zlib) as Data
        } catch {
            return nil
        }
        guard raw.count >= 4, raw.count <= maxRawBytes else { return nil }
        let bytes = [UInt8](raw)
        guard bytes[0] == magic, bytes[1] == formatVersion else { return nil }
        let strokeCount = (Int(bytes[2]) << 8) | Int(bytes[3])
        guard strokeCount <= maxStrokes else { return nil }

        var index = 4
        var totalPoints = 0
        var strokes: [SketchyStroke] = []
        strokes.reserveCapacity(strokeCount)

        for _ in 0..<strokeCount {
            // style + count (2) + first point (2)
            guard index + 5 <= bytes.count else { return nil }
            let style = bytes[index]
            let ink = Int(style & 0x0F)
            let size = Int(style >> 4)
            guard ink <= SketchyInk.eraser, size <= 1 else { return nil }
            let count = (Int(bytes[index + 1]) << 8) | Int(bytes[index + 2])
            guard count >= 1, count <= maxPointsPerStroke else { return nil }
            totalPoints += count
            guard totalPoints <= maxTotalPoints else { return nil }

            var x = Int(bytes[index + 3])
            var y = Int(bytes[index + 4])
            index += 5
            var points: [CGPoint] = []
            points.reserveCapacity(count)
            points.append(unitPoint(x, y))

            for _ in stride(from: 1, to: count, by: 1) {
                guard index < bytes.count else { return nil }
                if bytes[index] == escape {
                    guard index + 3 <= bytes.count else { return nil }
                    x = Int(bytes[index + 1])
                    y = Int(bytes[index + 2])
                    index += 3
                } else {
                    guard index + 2 <= bytes.count else { return nil }
                    x += Int(Int8(bitPattern: bytes[index]))
                    y += Int(Int8(bitPattern: bytes[index + 1]))
                    index += 2
                    guard (0...255).contains(x), (0...255).contains(y) else { return nil }
                }
                points.append(unitPoint(x, y))
            }
            strokes.append(SketchyStroke(ink: ink, size: size, points: points))
        }
        guard index == bytes.count else { return nil }
        return strokes
    }

    private static func unitPoint(_ x: Int, _ y: Int) -> CGPoint {
        CGPoint(x: CGFloat(x) / 255, y: CGFloat(y) / 255)
    }
}
