import SwiftUI

/// One letter tile. When its `mark` arrives it flips over on its horizontal axis and lands
/// showing its colour: the screen's signature moment. Each tile in a row waits `flipDelay`,
/// so a scored row turns over left to right.
@MainActor
struct FirewordsTile: View {
    let letter: Character?
    let mark: FirewordsMark?
    let size: CGFloat
    let flipDelay: Double
    /// Reveal screen: keep the letter hidden until the tile has turned over.
    let hidesLetterUntilScored: Bool

    @State private var shownMark: FirewordsMark?
    @State private var angle: Double = 0
    @State private var pop: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(letter: Character?, mark: FirewordsMark?, size: CGFloat,
         flipDelay: Double = 0, hidesLetterUntilScored: Bool = false) {
        self.letter = letter
        self.mark = mark
        self.size = size
        self.flipDelay = flipDelay
        self.hidesLetterUntilScored = hidesLetterUntilScored
        _shownMark = State(initialValue: mark)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: FirewordsStyle.tileRadius, style: .continuous)
                .fill(fillColor)
            if shownMark == nil {
                RoundedRectangle(cornerRadius: FirewordsStyle.tileRadius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 2)
            }
            if let letter, showsLetter {
                Text(String(letter))
                    .font(.system(size: size * 0.52, weight: .bold, design: .serif))
                    .foregroundStyle(HF.Palette.textPrimary)
            }
        }
        .frame(width: size, height: size)
        .scaleEffect(pop)
        .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
        .onChange(of: letter) { oldValue, newValue in
            guard oldValue == nil, newValue != nil, mark == nil, !reduceMotion else { return }
            popIn()
        }
        .onChange(of: mark) { _, newValue in
            flip(to: newValue)
        }
    }

    private var showsLetter: Bool {
        !(hidesLetterUntilScored && shownMark == nil)
    }

    private var fillColor: Color {
        guard let shownMark else { return HF.Palette.background }
        return FirewordsStyle.fill(for: shownMark)
    }

    private var borderColor: Color {
        (letter == nil || hidesLetterUntilScored) ? FirewordsStyle.emptyBorder : FirewordsStyle.typedBorder
    }

    private func popIn() {
        withAnimation(.easeOut(duration: 0.06)) {
            pop = 1.08
        } completion: {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.6)) {
                pop = 1
            }
        }
    }

    private func flip(to newMark: FirewordsMark?) {
        guard let newMark else {
            shownMark = nil
            angle = 0
            return
        }
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.25).delay(flipDelay)) {
                shownMark = newMark
            }
            return
        }
        let half = FirewordsTiming.flipHalf
        let delay = flipDelay
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: FirewordsTiming.nanos(delay))
            withAnimation(.easeIn(duration: half)) {
                angle = 90
            }
            try? await Task.sleep(nanoseconds: FirewordsTiming.nanos(half))
            // Edge-on: swap the face without animation, then land.
            shownMark = newMark
            withAnimation(.easeOut(duration: half)) {
                angle = 0
            }
        }
    }
}

/// Colour-only six-row board for the results list. Empty rows stay as outlines,
/// so everyone's grids line up.
@MainActor
struct FirewordsMiniGrid: View {
    let rows: [[FirewordsMark]]
    var cell: CGFloat = 12
    var gap: CGFloat = 4

    var body: some View {
        VStack(spacing: gap) {
            ForEach(0..<FirewordsGame.maxGuesses, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<FirewordsGame.wordLength, id: \.self) { col in
                        square(row: row, col: col)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FirewordsSpeech.colours(rows))
    }

    @ViewBuilder
    private func square(row: Int, col: Int) -> some View {
        if let mark = markAt(row: row, col: col) {
            RoundedRectangle(cornerRadius: FirewordsStyle.miniRadius, style: .continuous)
                .fill(FirewordsStyle.fill(for: mark))
                .frame(width: cell, height: cell)
        } else {
            RoundedRectangle(cornerRadius: FirewordsStyle.miniRadius, style: .continuous)
                .strokeBorder(FirewordsStyle.emptyBorder, lineWidth: 1)
                .frame(width: cell, height: cell)
        }
    }

    private func markAt(row: Int, col: Int) -> FirewordsMark? {
        guard row >= 0, row < rows.count, col >= 0, col < rows[row].count else { return nil }
        return rows[row][col]
    }
}
