import Messages
import SwiftUI
import UIKit

/// Builds the iMessage bubble for a round. Used by the extension (send in chat) and the
/// app (host's send sheet). The card shows the game and counts only — never anyone's answers.
@MainActor
enum BubbleBuilder {
    static func message(for payload: BubblePayload, session: MSSession?, summary: String) -> MSMessage? {
        guard let url = BubbleCodec.url(for: payload) else { return nil }
        let info = GameCatalog.info(payload.round.gameID)
        let played = payload.round.entries.count
        let total = max(payload.participants, played)
        let streak = payload.family.displayStreak()

        let layout = MSMessageTemplateLayout()
        layout.image = render(BubbleCard(info: info, played: played, total: total, streak: streak,
                                         streakTitle: payload.family.streakMode.title))
        layout.caption = "fam · \(info.title)"
        layout.subcaption = played == 0 ? "Tap to play" : "\(played) of \(total) played · tap to play"

        let message = MSMessage(session: session ?? MSSession())
        message.url = url
        message.layout = layout
        message.summaryText = summary
        return message
    }

    private static func render<V: View>(_ view: V) -> UIImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// The picture inside the bubble.
struct BubbleCard: View {
    let info: GameInfo
    let played: Int
    let total: Int
    let streak: Int
    let streakTitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: HF.Space.s) {
            HStack {
                Image(systemName: info.symbol)
                    .font(.system(size: 18, weight: .semibold))
                Text(info.title.uppercased())
                    .font(.system(size: 12, weight: .bold))
                    .tracking(1.2)
                Spacer()
                if streak > 0 {
                    HStack(spacing: 3) {
                        Text("\(streak)").font(.system(size: 15, weight: .bold, design: .rounded))
                        Image(systemName: "flame.fill").foregroundStyle(HF.Palette.flame)
                    }
                    .accessibilityLabel("\(streakTitle) \(streak)")
                }
            }
            .foregroundStyle(.white)
            Spacer(minLength: 0)
            Text(info.tagline)
                .font(HF.Typeface.cardCopy)
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            HFPill(text: played == 0 ? "New today" : "\(played) of \(total) played",
                   symbol: played == 0 ? "sparkles" : "person.2.fill")
        }
        .padding(HF.Space.m)
        .frame(width: 300, height: 190, alignment: .topLeading)
        .background(info.tint)
        .environment(\.colorScheme, .dark)
    }
}
