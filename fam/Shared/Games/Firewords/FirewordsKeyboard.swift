import SwiftUI

/// On-screen QWERTY. Each key's hit area is its whole cell (key plus half the gap around it),
/// so narrow phones still get forgiving taps. Keys take the best colour known so far.
@MainActor
struct FirewordsKeyboard: View {
    let states: [Character: FirewordsMark]
    /// Width of one letter cell; the keyboard is 10 cells wide.
    let unit: CGFloat
    let keyHeight: CGFloat
    /// Five letters typed: Enter lights up in ember.
    let enterReady: Bool
    let onLetter: (Character) -> Void
    let onDelete: () -> Void
    let onEnter: () -> Void

    private static let topRow: [Character] = Array("QWERTYUIOP")
    private static let middleRow: [Character] = Array("ASDFGHJKL")
    private static let bottomRow: [Character] = Array("ZXCVBNM")

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Self.topRow, id: \.self) { letter in
                    letterKey(letter)
                }
            }
            HStack(spacing: 0) {
                ForEach(Self.middleRow, id: \.self) { letter in
                    letterKey(letter)
                }
            }
            HStack(spacing: 0) {
                enterKey
                ForEach(Self.bottomRow, id: \.self) { letter in
                    letterKey(letter)
                }
                deleteKey
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var cellHeight: CGFloat { keyHeight + FirewordsLayout.keyRowGap }

    private func letterKey(_ letter: Character) -> some View {
        let state = states[letter]
        return Button {
            onLetter(letter)
        } label: {
            keyFace(fill: FirewordsStyle.keyFill(for: state)) {
                Text(String(letter))
                    .font(HF.Typeface.bodyBold)
                    .foregroundStyle(state == .absent ? HF.Palette.textMuted : HF.Palette.textPrimary)
            }
        }
        .buttonStyle(FirewordsKeyButtonStyle())
        .frame(width: unit, height: cellHeight)
        .accessibilityLabel(String(letter))
        .accessibilityValue(state?.spoken ?? "")
    }

    private var enterKey: some View {
        Button(action: onEnter) {
            keyFace(fill: enterReady ? HF.Palette.ember : FirewordsStyle.keyIdle) {
                Text("ENTER")
                    .font(HF.Typeface.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(HF.Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .buttonStyle(FirewordsKeyButtonStyle())
        .frame(width: unit * 1.5, height: cellHeight)
        .animation(.easeOut(duration: 0.15), value: enterReady)
        .accessibilityLabel("Submit guess")
    }

    private var deleteKey: some View {
        Button(action: onDelete) {
            keyFace(fill: FirewordsStyle.keyIdle) {
                Image(systemName: "delete.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(HF.Palette.textPrimary)
            }
        }
        .buttonStyle(FirewordsKeyButtonStyle())
        .frame(width: unit * 1.5, height: cellHeight)
        .accessibilityLabel("Delete letter")
    }

    private func keyFace<Content: View>(fill: Color, @ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: HF.Radius.key, style: .continuous)
                    .fill(fill)
            )
            .padding(.horizontal, FirewordsLayout.keyGap / 2)
            .padding(.vertical, FirewordsLayout.keyRowGap / 2)
            .contentShape(Rectangle())
    }
}

struct FirewordsKeyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}
