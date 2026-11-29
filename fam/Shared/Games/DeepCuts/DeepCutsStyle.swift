import SwiftUI

/// Deep Cuts look: teal at the surface, near-black navy at depth, monospaced numerals
/// as a nod to arcade depth meters. Built on HF tokens; only the sea colours are local.
enum DeepCutsStyle {
    static let surfaceTeal = HF.Palette.deepCuts                              // #0A738C
    static let foam = Color(red: 0.45, green: 0.82, blue: 0.86)              // #73D1DB readable teal on black
    static let navy = Color(red: 0.04, green: 0.11, blue: 0.19)              // #0A1C30
    static let abyss = Color(red: 0.01, green: 0.03, blue: 0.07)             // #030812

    /// Card fill: the water column, light to dark.
    static var water: LinearGradient {
        LinearGradient(colors: [surfaceTeal, navy, abyss], startPoint: .top, endPoint: .bottom)
    }

    static let heroNumber = Font.system(size: 44, weight: .bold, design: .monospaced)
    static let number = HF.Typeface.number
    static let smallNumber = Font.system(size: 13, weight: .bold, design: .monospaced)
    static let label = Font.system(size: 12, weight: .semibold, design: .monospaced)
    static let prompt = Font.system(size: 17, weight: .semibold, design: .serif)

    /// Six clearly distinct hues, each ≥ 7:1 on the abyss badge fill. Always paired with
    /// a tier number, pip count and name, so colour is never the only cue.
    static func tierColor(_ tier: Int) -> Color {
        switch tier {
        case 1: return Color(red: 0.84, green: 0.80, blue: 0.71)   // #D6CCB5 sand
        case 2: return Color(red: 0.42, green: 0.80, blue: 0.60)   // #6BCC99 sea grass
        case 3: return Color(red: 0.38, green: 0.71, blue: 0.95)   // #61B5F2 lagoon
        case 4: return Color(red: 0.66, green: 0.59, blue: 1.00)   // #A896FF glow violet
        case 5: return Color(red: 1.00, green: 0.50, blue: 0.62)   // #FF809E coral
        case 6: return Color(red: 1.00, green: 0.79, blue: 0.29)   // #FFC94A sunken gold
        default: return HF.Palette.textMuted
        }
    }

    static func tierName(_ tier: Int) -> String {
        switch tier {
        case 1: return "Shallows"
        case 2: return "Reef"
        case 3: return "Drop-off"
        case 4: return "Twilight"
        case 5: return "Midnight"
        case 6: return "Abyss"
        default: return "Not on our list"
        }
    }

    /// A title for a total depth, scaled to the round length.
    static func diverTitle(for depth: Int) -> String {
        let deepest = Double(max(1, DeepCutsGame.maxBaseDepth))
        switch Double(depth) / deepest {
        case ..<0.125: return "Snorkeler"
        case ..<0.3: return "Reef diver"
        case ..<0.55: return "Twilight diver"
        case ..<0.85: return "Midnight diver"
        default: return "Abyss explorer"
        }
    }

    /// Gauge position 0…1. Square-root scale so the first answers visibly sink.
    static func gaugeFraction(for depth: Int, maxDepth: Int) -> CGFloat {
        guard maxDepth > 0 else { return 0 }
        let linear = min(max(Double(depth) / Double(maxDepth), 0), 1)
        return CGFloat(linear.squareRoot())
    }
}

// MARK: - Tier badge

/// Six square pips (filled up to the tier) + "T4" + optional name, on a dark capsule.
struct DeepCutsTierBadge: View {
    let tier: Int
    var showsName = true

    var body: some View {
        let color = DeepCutsStyle.tierColor(tier)
        HStack(spacing: 6) {
            DeepCutsTierPips(tier: tier, color: color)
            Text("T\(tier)")
                .font(DeepCutsStyle.smallNumber)
            if showsName {
                Text(DeepCutsStyle.tierName(tier))
                    .font(HF.Typeface.caption)
            }
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(DeepCutsStyle.abyss.opacity(0.85)))
        .overlay(Capsule().strokeBorder(color.opacity(0.55), lineWidth: 1))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tier \(tier) of \(DeepCutsGame.maxTier), \(DeepCutsStyle.tierName(tier))")
    }
}

struct DeepCutsTierPips: View {
    let tier: Int
    let color: Color

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...DeepCutsGame.maxTier, id: \.self) { step in
                Rectangle()
                    .fill(step <= tier ? color : color.opacity(0.22))
                    .frame(width: 4, height: 8)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A row of small squares, one per question, coloured by the tier scored.
/// `nil` = not answered yet (or not in this person's round), 0 = not on our list.
struct DeepCutsDiveLog: View {
    let tiers: [Int?]
    var current: Int? = nil

    var body: some View {
        HStack(spacing: HF.Space.xs) {
            ForEach(tiers.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(fill(for: tiers[index]))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .strokeBorder(index == current ? DeepCutsStyle.foam : Color.clear, lineWidth: 1.5)
                    )
                    .frame(width: 12, height: 12)
            }
        }
        .accessibilityHidden(true)
    }

    private func fill(for tier: Int?) -> Color {
        guard let tier else { return HF.Palette.surfaceRaised }
        return tier > 0 ? DeepCutsStyle.tierColor(tier) : HF.Palette.textMuted.opacity(0.35)
    }
}

// MARK: - Depth gauge (signature detail)

/// A vertical water column that sinks as the score grows. With no markers it shows one
/// ember "diver" at `depth` (play screen); with markers it shows the whole family (reveal),
/// and everyone sinks to their depth when the gauge appears.
struct DeepCutsDepthGauge: View {
    struct Marker: Identifiable, Equatable {
        let id: String          // userID
        let name: String
        let initial: String
        let depth: Int
        let isMe: Bool
    }

    let depth: Int
    let maxDepth: Int
    let height: CGFloat
    let markers: [Marker]
    let showsScale: Bool

    init(depth: Int, maxDepth: Int, height: CGFloat, markers: [Marker] = [], showsScale: Bool = false) {
        self.depth = depth
        self.maxDepth = maxDepth
        self.height = height
        self.markers = markers
        self.showsScale = showsScale
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false

    private let trackWidth: CGFloat = 12
    private let diverSize: CGFloat = 20
    private let markerSize: CGFloat = 24
    private let labelWidth: CGFloat = 32
    private let maxColumns = 3
    private let ticks = [100, 200, 400, 800]

    private struct Placed: Identifiable {
        let marker: Marker
        let column: Int
        var id: String { marker.id }
    }

    var body: some View {
        let placed = placedMarkers()
        let columns = (placed.map { $0.column }.max() ?? 0) + 1
        let trackX: CGFloat = showsScale ? labelWidth + HF.Space.xs : (markers.isEmpty ? (diverSize - trackWidth) / 2 : 0)
        let markersX = trackX + trackWidth + HF.Space.s
        let width: CGFloat = markers.isEmpty
            ? trackX + trackWidth + (diverSize - trackWidth) / 2
            : markersX + CGFloat(columns) * (markerSize + HF.Space.xs)

        ZStack(alignment: .topLeading) {
            Capsule()
                .fill(LinearGradient(
                    colors: [DeepCutsStyle.foam, DeepCutsStyle.surfaceTeal, DeepCutsStyle.navy, DeepCutsStyle.abyss],
                    startPoint: .top, endPoint: .bottom
                ))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
                .frame(width: trackWidth, height: height)
                .offset(x: trackX)

            ForEach(ticks.filter { $0 < maxDepth }, id: \.self) { tick in
                let y = DeepCutsStyle.gaugeFraction(for: tick, maxDepth: maxDepth) * height
                Rectangle()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: trackWidth - 4, height: 1)
                    .offset(x: trackX + 2, y: y)
                if showsScale {
                    Text("\(tick)")
                        .font(DeepCutsStyle.label)
                        .foregroundStyle(Color.white.opacity(0.6))
                        .frame(width: labelWidth, alignment: .trailing)
                        .offset(y: y - 8)
                }
            }

            if markers.isEmpty {
                diver
                    .offset(x: trackX + trackWidth / 2 - diverSize / 2,
                            y: top(for: settled ? depth : 0, size: diverSize))
            } else {
                ForEach(placed) { item in
                    let markerTop = top(for: settled ? item.marker.depth : 0, size: markerSize)
                    let lead = markersX + CGFloat(item.column) * (markerSize + HF.Space.xs)
                    Rectangle()
                        .fill(Color.white.opacity(item.marker.isMe ? 0.7 : 0.3))
                        .frame(width: lead - (trackX + trackWidth), height: 1)
                        .offset(x: trackX + trackWidth, y: markerTop + markerSize / 2)
                    markerView(item.marker)
                        .offset(x: lead, y: markerTop)
                }
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .animation(reduceMotion ? nil : Animation.spring(response: 0.6, dampingFraction: 0.68), value: depth)
        .onAppear {
            guard !settled else { return }
            if reduceMotion {
                settled = true
            } else {
                withAnimation(Animation.spring(response: 0.9, dampingFraction: 0.75).delay(0.2)) {
                    settled = true
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Depth gauge")
        .accessibilityValue(accessibilityText)
    }

    private var diver: some View {
        Image(systemName: "arrow.down")
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(Color.white)
            .frame(width: diverSize, height: diverSize)
            .background(Circle().fill(HF.Palette.ember))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5))
            .shadow(color: HF.Palette.ember.opacity(0.6), radius: 6)
    }

    private func markerView(_ marker: Marker) -> some View {
        ZStack {
            Circle().fill(marker.isMe ? HF.Palette.ember : HF.Palette.surfaceRaised)
            Circle().strokeBorder(Color.white.opacity(marker.isMe ? 0.9 : 0.45), lineWidth: 1.5)
            if marker.isMe {
                Image(systemName: "person.fill")
                    .font(.system(size: 11, weight: .bold))
            } else {
                Text(marker.initial)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
            }
        }
        .foregroundStyle(Color.white)
        .frame(width: markerSize, height: markerSize)
    }

    /// Top edge for an item of `size` centred on `depth`, kept inside the gauge.
    private func top(for depth: Int, size: CGFloat) -> CGFloat {
        let centre = DeepCutsStyle.gaugeFraction(for: depth, maxDepth: maxDepth) * height
        return min(max(centre - size / 2, 0), max(0, height - size))
    }

    /// Markers that would overlap move into the next column (up to `maxColumns`).
    private func placedMarkers() -> [Placed] {
        var lastTop: [CGFloat] = []
        var result: [Placed] = []
        for marker in markers.sorted(by: { $0.depth < $1.depth }) {
            let y = top(for: marker.depth, size: markerSize)
            var column = 0
            while column < lastTop.count, column < maxColumns - 1, y - lastTop[column] < markerSize {
                column += 1
            }
            if column < lastTop.count {
                lastTop[column] = y
            } else {
                lastTop.append(y)
            }
            result.append(Placed(marker: marker, column: column))
        }
        return result
    }

    private var accessibilityText: String {
        if markers.isEmpty { return "\(depth) metres" }
        return markers.map { "\($0.name), \($0.depth) metres" }.joined(separator: "; ")
    }
}
