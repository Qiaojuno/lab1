import SwiftUI

/// The saturated question card: category pill, then the question in serif.
/// `isHero` makes it the big card on the play screen; the reveal uses the quieter size.
struct FiresidePromptCard: View {
    let prompt: FiresidePrompt
    var isHero: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: isHero ? HF.Space.l : HF.Space.m) {
            HStack(alignment: .center) {
                HFPill(text: prompt.category.label, tint: .white)
                Spacer(minLength: 0)
                Image(systemName: FiresideGame.info.symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.4))
                    .accessibilityHidden(true)
            }
            Text(prompt.text)
                .font(isHero ? HF.Typeface.display : HF.Typeface.cardCopy)
                .foregroundStyle(.white)
                .lineSpacing(isHero ? 4 : 2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(isHero ? HF.Space.l : HF.Space.m + HF.Space.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous)
                .fill(FiresideGame.info.tint.gradient)
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// "2 answered — answer to see theirs", over blurred placeholder rows.
/// Placeholder shapes only, never real names or text.
struct FiresideLockedCard: View {
    let count: Int

    var body: some View {
        HFCard {
            VStack(alignment: .leading, spacing: HF.Space.m) {
                HStack(spacing: HF.Space.s) {
                    Image(systemName: "lock.fill")
                        .font(HF.Typeface.caption)
                        .foregroundStyle(HF.Palette.ember)
                        .accessibilityHidden(true)
                    Text("\(count) answered — answer to see theirs")
                        .font(HF.Typeface.bodyBold)
                        .foregroundStyle(HF.Palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: HF.Space.m) {
                    ForEach(0..<min(max(count, 0), 3), id: \.self) { index in
                        placeholderRow(index)
                    }
                }
                .blur(radius: 4)
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func placeholderRow(_ index: Int) -> some View {
        // Fixed, varied line lengths so the rows read as "text" without being text.
        let firstGap: [CGFloat] = [40, 96, 64]
        let secondGap: [CGFloat] = [120, 72, 152]
        let slot = index % 3
        return HStack(alignment: .top, spacing: HF.Space.m) {
            Circle()
                .fill(HF.Palette.surfaceRaised)
                .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: HF.Space.s) {
                HStack(spacing: 0) {
                    Capsule().fill(HF.Palette.textMuted.opacity(0.5)).frame(height: 10)
                    Spacer(minLength: firstGap[slot])
                }
                HStack(spacing: 0) {
                    Capsule().fill(HF.Palette.textMuted.opacity(0.32)).frame(height: 8)
                    Spacer(minLength: secondGap[slot])
                }
            }
            .padding(.top, HF.Space.xs)
        }
    }
}

/// Signature detail for the reveal: answer cards fade and rise in a short stagger.
/// With Reduce Motion on, they only fade.
struct FiresideRiseIn: ViewModifier {
    let order: Int
    let isVisible: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible || reduceMotion ? 0 : HF.Space.l)
            .animation(riseAnimation, value: isVisible)
    }

    private var riseAnimation: Animation {
        if reduceMotion { return .easeOut(duration: 0.2) }
        let step = Double(min(order, 6)) * 0.08
        return .spring(response: 0.5, dampingFraction: 0.86).delay(0.1 + step)
    }
}
