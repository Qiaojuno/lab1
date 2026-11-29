import Foundation
import SwiftUI

/// Firewords' own colours on top of the HF tokens: the classic dark word-game palette.
enum FirewordsStyle {
    static let correct = rgb(0x538D4E)
    static let present = rgb(0xB59F3B)
    static let absent = rgb(0x3A3A3C)
    static let emptyBorder = rgb(0x3A3A3C)
    /// Border of a tile that has a letter but hasn't been scored yet.
    static let typedBorder = rgb(0x6B6B6E)
    /// Keys we know nothing about yet. Lighter than `absent`, so used-up keys visibly recede.
    static let keyIdle = rgb(0x5E5E61)

    static let tileRadius: CGFloat = 8
    static let miniRadius: CGFloat = 3

    static func fill(for mark: FirewordsMark) -> Color {
        switch mark {
        case .correct: return correct
        case .present: return present
        case .absent: return absent
        }
    }

    static func keyFill(for mark: FirewordsMark?) -> Color {
        guard let mark else { return keyIdle }
        return fill(for: mark)
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}

/// Layout constants shared by the metrics and the views (kept outside any View type).
enum FirewordsLayout {
    static let tileGap: CGFloat = 8
    static let keyGap: CGFloat = 4
    static let keyRowGap: CGFloat = 8
    /// GameHeader (44) + spacing (8) + TurnTimerBar (~22).
    static let headerHeight: CGFloat = 74
}

/// Sizes for the play screen, worked out from the space the panel actually gives us,
/// so the whole board and keyboard fit an iPhone SE in the expanded Messages panel.
struct FirewordsMetrics {
    /// Below this the board and keyboard can't both fit (e.g. the compact Messages panel).
    static let minimumHeight: CGFloat = 440

    let tile: CGFloat
    let keyHeight: CGFloat
    let keyUnit: CGFloat
    let sectionGap: CGFloat
    let sidePadding: CGFloat

    init(size: CGSize) {
        let height = max(0, size.height)
        let width = max(0, size.width)
        sidePadding = HF.Space.s
        sectionGap = height < 640 ? HF.Space.s : HF.Space.m
        keyHeight = min(56, max(40, (height * 0.075).rounded()))
        keyUnit = max(0, (width - sidePadding * 2) / 10)

        let keyboardHeight = (keyHeight + FirewordsLayout.keyRowGap) * 3
        let gridHeight = height - HF.Space.s * 2 - FirewordsLayout.headerHeight - keyboardHeight - sectionGap * 2
        let byHeight = (gridHeight - FirewordsLayout.tileGap * 5) / 6
        let byWidth = (width - HF.Space.xl - FirewordsLayout.tileGap * 4) / 5
        let best: CGFloat = min(62, byHeight, byWidth)
        tile = max(24, best).rounded(.down)
    }
}

/// Side-to-side shake for a rejected row. Rests at every whole number, so bumping
/// `animatableData` by one plays exactly one shake.
struct FirewordsShake: GeometryEffect {
    var travel: CGFloat
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let wave = sin(Double(animatableData) * Double.pi * 6)
        return ProjectionTransform(CGAffineTransform(translationX: travel * CGFloat(wave), y: 0))
    }
}

enum FirewordsFormat {
    /// "1:42". Tolerates garbage from other phones (negative, NaN, huge).
    static func clock(_ seconds: Double) -> String {
        let safe = seconds.isFinite ? min(max(seconds, 0), 5999) : 0
        let whole = Int(safe.rounded())
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    /// Display names come from other phones: keep them short.
    static func name(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Someone" }
        return String(trimmed.prefix(32))
    }
}
