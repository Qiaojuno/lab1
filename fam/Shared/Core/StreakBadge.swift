import SwiftUI

/// Streak number with a flame (SF Symbol, not emoji).
struct StreakBadge: View {
    let value: Int
    let title: String

    var body: some View {
        HStack(spacing: 4) {
            Text("\(value)")
                .font(HF.Typeface.bigNumber)
                .foregroundStyle(HF.Palette.textPrimary)
                .contentTransition(.numericText())
            Image(systemName: "flame.fill")
                .font(.system(size: 26))
                .foregroundStyle(value > 0 ? HF.Palette.flame : HF.Palette.textMuted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value)")
    }
}
