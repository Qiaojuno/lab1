import SwiftUI

// Shared building blocks every game uses, so the four games feel like one app.

/// Game screen header: tinted symbol tile, serif title, optional subtitle.
struct GameHeader: View {
    let info: GameInfo
    var subtitle: String? = nil

    var body: some View {
        HStack(spacing: HF.Space.m) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(info.tint)
                .frame(width: 44, height: 44)
                .overlay(
                    Image(systemName: info.symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(info.title)
                    .font(HF.Typeface.display)
                    .foregroundStyle(HF.Palette.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(HF.Typeface.caption)
                        .foregroundStyle(HF.Palette.textSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Full-width primary action.
struct HFPrimaryButtonStyle: ButtonStyle {
    var tint: Color = HF.Palette.ember

    func makeBody(configuration: Configuration) -> some View {
        HFPrimaryButtonBody(configuration: configuration, tint: tint)
    }
}

private struct HFPrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(HF.Typeface.bodyBold)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: HF.Radius.control, style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? 0.8 : 1))
            )
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// Small capsule label ("New", "3 of 5 played").
struct HFPill: View {
    let text: String
    var symbol: String? = nil
    var tint: Color = .white

    var body: some View {
        HStack(spacing: HF.Space.xs) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(HF.Typeface.caption)
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(tint.opacity(0.16)))
    }
}

/// Dark card surface used for result rows and panels.
struct HFCard<Content: View>: View {
    var padding: CGFloat = HF.Space.m
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous)
                    .fill(HF.Palette.surface)
            )
    }
}

/// "3 of 5 played" — counts only, never names (no guilt).
struct WaitingFooter: View {
    let session: GameSession

    var body: some View {
        HStack(spacing: HF.Space.s) {
            Image(systemName: session.waitingCount == 0 ? "checkmark.circle.fill" : "hourglass")
            Text(session.waitingCount == 0
                 ? "Everyone's played"
                 : "\(session.playedCount) of \(session.context.participantCount) played")
        }
        .font(HF.Typeface.caption)
        .foregroundStyle(HF.Palette.textSecondary)
        .frame(maxWidth: .infinity)
    }
}

/// Heart / laugh / "Tell me more" under someone's result. No reply box: react, don't advise.
struct ReactionBar: View {
    let session: GameSession
    let targetID: String

    var body: some View {
        HStack(spacing: HF.Space.s) {
            reactionButton(.love, symbol: "heart", filled: "heart.fill", label: "Love")
            reactionButton(.laugh, symbol: "face.smiling", filled: "face.smiling.inverse", label: "Haha")
            let asked = session.myReaction(to: targetID) == .tellMeMore
            Button {
                session.react(to: targetID, with: asked ? nil : .tellMeMore)
            } label: {
                Label(asked ? "Asked for more" : "Tell me more",
                      systemImage: asked ? "checkmark" : "bubble.left")
                    .font(HF.Typeface.caption)
                    .padding(.horizontal, 14)
                    .frame(minHeight: HF.minTap)
                    .background(Capsule().fill(asked ? HF.Palette.ember : HF.Palette.surfaceRaised))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
    }

    private func reactionButton(_ reaction: Reaction, symbol: String, filled: String, label: String) -> some View {
        let isOn = session.myReaction(to: targetID) == reaction
        let count = session.reactionCount(for: targetID, reaction)
        return Button {
            session.react(to: targetID, with: isOn ? nil : reaction)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isOn ? filled : symbol)
                if count > 0 { Text("\(count)").monospacedDigit() }
            }
            .font(HF.Typeface.caption)
            .padding(.horizontal, 12)
            .frame(minWidth: HF.minTap, minHeight: HF.minTap)
            .background(Capsule().fill(isOn ? HF.Palette.ember.opacity(0.22) : HF.Palette.surfaceRaised))
            .foregroundStyle(isOn ? HF.Palette.ember : .white)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// "Play this again?" — feeds the family's like-rate for the randomizer.
struct LikePrompt: View {
    let session: GameSession

    var body: some View {
        let vote = session.myEntry?.liked
        HStack(spacing: HF.Space.m) {
            Text(vote == nil ? "Play this again?" : "Thanks — noted")
                .font(HF.Typeface.bodyBold)
                .foregroundStyle(HF.Palette.textPrimary)
            Spacer()
            voteButton(liked: true, symbol: "hand.thumbsup", selected: vote == true)
            voteButton(liked: false, symbol: "hand.thumbsdown", selected: vote == false)
        }
        .padding(HF.Space.m)
        .background(RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous).fill(HF.Palette.surface))
    }

    private func voteButton(liked: Bool, symbol: String, selected: Bool) -> some View {
        Button { session.vote(liked: liked) } label: {
            Image(systemName: selected ? symbol + ".fill" : symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: HF.minTap, height: HF.minTap)
                .background(Circle().fill(selected ? HF.Palette.ember : HF.Palette.surfaceRaised))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(liked ? "Yes, again" : "Not for us")
    }
}
