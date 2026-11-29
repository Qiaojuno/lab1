import SwiftUI

// Small building blocks shared by Sketchy's three phases.

enum SketchyStyle {
    static var tint: Color { SketchyGame.info.tint }
    /// Warm ember gradient for the "your turn" poster card.
    static let posterTop = Color(red: 1.00, green: 0.50, blue: 0.16)
    static let posterBottom = Color(red: 0.91, green: 0.33, blue: 0.06)
    static let quote = Font.system(size: 20, weight: .medium, design: .serif).italic()
}

/// Saturated ember card with serif copy and a white action button: the moment before your
/// clock starts. Nothing is timed until you tap.
struct SketchyIntroCard: View {
    let kicker: String
    let headline: String
    let detail: String
    let buttonTitle: String
    let buttonSymbol: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: HF.Space.s) {
            Image(systemName: "scribble.variable")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.9))
                .padding(.bottom, HF.Space.m)
                .accessibilityHidden(true)
            Text(kicker)
                .font(HF.Typeface.caption)
                .foregroundStyle(Color.white.opacity(0.85))
            Text(headline)
                .font(HF.Typeface.cardCopy)
                .foregroundStyle(Color.white)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .font(HF.Typeface.body)
                .foregroundStyle(Color.white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                Label(buttonTitle, systemImage: buttonSymbol)
            }
            .buttonStyle(SketchyInvertedButtonStyle())
            .padding(.top, HF.Space.m)
        }
        .padding(HF.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous)
                .fill(LinearGradient(colors: [SketchyStyle.posterTop, SketchyStyle.posterBottom],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
    }
}

/// White button that sits on the ember poster card.
struct SketchyInvertedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(HF.Typeface.bodyBold)
            .foregroundStyle(Color(white: 0.08))
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: HF.Radius.control, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.85 : 1))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

struct SketchyRule: Identifiable {
    let symbol: String
    let text: String
    var id: String { symbol + text }
}

struct SketchyRuleList: View {
    let rules: [SketchyRule]

    var body: some View {
        VStack(alignment: .leading, spacing: HF.Space.m) {
            ForEach(rules) { rule in
                HStack(alignment: .firstTextBaseline, spacing: HF.Space.m) {
                    Image(systemName: rule.symbol)
                        .font(HF.Typeface.bodyBold)
                        .foregroundStyle(SketchyStyle.tint)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text(rule.text)
                        .font(HF.Typeface.body)
                        .foregroundStyle(HF.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, HF.Space.xs)
    }
}

/// Letter blanks for the secret word, e.g. "_ _ _   _ _ _ _ _" for "ice cream".
struct SketchyBlanks: View {
    let parts: [Int]

    var body: some View {
        VStack(spacing: HF.Space.s) {
            ViewThatFits(in: .horizontal) {
                row(slot: 18, gap: 6, wordGap: 16)
                row(slot: 12, gap: 4, wordGap: 10)
                row(slot: 8, gap: 3, wordGap: 8)
            }
            Text(summary)
                .font(HF.Typeface.caption)
                .foregroundStyle(HF.Palette.textMuted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The word has " + summary)
    }

    private func row(slot: CGFloat, gap: CGFloat, wordGap: CGFloat) -> some View {
        HStack(spacing: wordGap) {
            ForEach(Array(parts.enumerated()), id: \.offset) { pair in
                HStack(spacing: gap) {
                    ForEach(0..<max(pair.element, 0), id: \.self) { _ in
                        Capsule()
                            .fill(HF.Palette.textSecondary)
                            .frame(width: slot, height: 4)
                    }
                }
            }
        }
        .frame(height: 24, alignment: .bottom)
    }

    private var summary: String {
        let letters = parts.reduce(0, +)
        if parts.count > 1 { return "\(parts.count) words, \(letters) letters" }
        return "\(letters) letters"
    }
}

/// Three small dots: guesses you still have.
struct SketchyTriesLeft: View {
    let remaining: Int

    var body: some View {
        HStack(spacing: HF.Space.xs) {
            ForEach(0..<SketchyGame.maxGuesses, id: \.self) { index in
                Circle()
                    .fill(index < remaining ? SketchyStyle.tint : HF.Palette.surfaceRaised)
                    .frame(width: 8, height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(max(remaining, 0)) of \(SketchyGame.maxGuesses) guesses left")
    }
}

/// Friendly dead end for a drawing that arrived damaged. Never crash on someone else's data.
struct SketchyLoadFailure: View {
    let onSkip: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.l) {
                GameHeader(info: SketchyGame.info, subtitle: "Today's drawing")
                HFCard {
                    VStack(alignment: .leading, spacing: HF.Space.s) {
                        Image(systemName: "scribble")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(HF.Palette.textMuted)
                            .accessibilityHidden(true)
                        Text("Couldn't load the drawing")
                            .font(HF.Typeface.heading)
                            .foregroundStyle(HF.Palette.textPrimary)
                        Text("It didn't arrive in one piece. Skip this one and you'll still see how everyone else did.")
                            .font(HF.Typeface.body)
                            .foregroundStyle(HF.Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button(action: onSkip) {
                    Label("Skip this round", systemImage: "forward.end")
                }
                .buttonStyle(HFPrimaryButtonStyle(tint: HF.Palette.surfaceRaised))
            }
            .padding(HF.Space.m)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
