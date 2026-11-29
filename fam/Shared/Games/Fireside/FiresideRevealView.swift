import SwiftUI

/// One line in the reveal: an answer card or a quiet "Skipped today" line.
struct FiresideRow: Identifiable {
    let id: String          // userID
    let name: String        // "You" for me, otherwise a clamped display name
    let text: String        // already sanitized when the entry was decoded
    let isSkipped: Bool
    let isMe: Bool
    var order: Int = 0      // position, for the rise-in stagger
}

/// Reveal phase: the question, everyone's answers (me first), reactions instead of replies,
/// then the shared waiting footer and like prompt. No reply or comment box on purpose.
@MainActor
struct FiresideRevealView: View {
    let session: GameSession

    @State private var newIDs: Set<String> = []
    @State private var isRevealed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Families are small; this only guards against a malformed bubble with huge entry lists.
    private static let maxRows = 30

    private var prompt: FiresidePrompt { FiresidePrompts.pick(seed: session.round.seed) }

    var body: some View {
        let rows = buildRows()
        let hasOthers = rows.contains { !$0.isMe }
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.l) {
                GameHeader(info: FiresideGame.info, subtitle: "Today's answers")
                FiresidePromptCard(prompt: prompt, isHero: false)
                VStack(alignment: .leading, spacing: HF.Space.m) {
                    ForEach(rows) { row in
                        rowView(row)
                            .modifier(FiresideRiseIn(order: row.order, isVisible: isRevealed, reduceMotion: reduceMotion))
                    }
                    if !hasOthers {
                        firstHereCard
                            .modifier(FiresideRiseIn(order: rows.count, isVisible: isRevealed, reduceMotion: reduceMotion))
                    }
                }
                WaitingFooter(session: session)
                LikePrompt(session: session)
            }
            .padding(.horizontal, HF.Space.m)
            .padding(.top, HF.Space.m)
            .padding(.bottom, HF.Space.xl)
        }
        .scrollIndicators(.hidden)
        .onAppear {
            refreshSeen()
            isRevealed = true
        }
        .onChange(of: session.round.entries.count) { _, _ in
            refreshSeen()
        }
    }

    // MARK: Rows

    /// Answers first (me first, then by finish time, as GameSession orders them), skips last.
    private func buildRows() -> [FiresideRow] {
        var answered: [FiresideRow] = []
        var skipped: [FiresideRow] = []
        for item in session.entries(as: FiresideEntry.self).prefix(Self.maxRows) {
            let row = FiresideRow(
                id: item.userID,
                name: item.isMe ? "You" : FiresideText.displayName(item.entry.name),
                text: item.value.text,
                isSkipped: item.value.skipped || item.value.text.isEmpty,
                isMe: item.isMe
            )
            if row.isSkipped {
                skipped.append(row)
            } else {
                answered.append(row)
            }
        }
        var ordered = answered + skipped
        for index in ordered.indices {
            ordered[index].order = index
        }
        return ordered
    }

    @ViewBuilder
    private func rowView(_ row: FiresideRow) -> some View {
        if row.isSkipped {
            skippedLine(row)
        } else {
            answerCard(row)
        }
    }

    private func answerCard(_ row: FiresideRow) -> some View {
        HFCard {
            VStack(alignment: .leading, spacing: HF.Space.s) {
                HStack(spacing: HF.Space.s) {
                    Text(row.name)
                        .font(HF.Typeface.bodyBold)
                        .foregroundStyle(row.isMe ? HF.Palette.textSecondary : HF.Palette.textPrimary)
                        .lineLimit(1)
                    if !row.isMe && newIDs.contains(row.id) {
                        HFPill(text: "New", tint: HF.Palette.ember)
                    }
                    Spacer(minLength: 0)
                }
                Text(row.text)
                    .font(HF.Typeface.body)
                    .foregroundStyle(HF.Palette.textPrimary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if row.isMe {
                    receivedReactions
                } else {
                    ReactionBar(session: session, targetID: row.id)
                        .padding(.top, HF.Space.s)
                }
            }
        }
        // Keeps stacked combining marks from another phone inside the card.
        .clipShape(RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous))
    }

    private func skippedLine(_ row: FiresideRow) -> some View {
        let line = "\(row.name) · Skipped today"
        return Text(line)
            .font(HF.Typeface.caption)
            .foregroundStyle(HF.Palette.textMuted)
            .lineLimit(1)
            .padding(.horizontal, HF.Space.m)
            .frame(maxWidth: .infinity, minHeight: HF.Space.l, alignment: .leading)
    }

    /// What my own answer got back. "Tell me more" is the nudge to keep talking in the chat.
    @ViewBuilder
    private var receivedReactions: some View {
        let myID = session.context.myID
        let love = session.reactionCount(for: myID, .love)
        let laugh = session.reactionCount(for: myID, .laugh)
        let more = session.reactionCount(for: myID, .tellMeMore)
        if love + laugh + more > 0 {
            let moreText: String = more == 1 ? "1 wants to hear more" : "\(more) want to hear more"
            let summary = Self.reactionSummary(love: love, laugh: laugh, moreText: more > 0 ? moreText : nil)
            HStack(spacing: HF.Space.m) {
                if love > 0 {
                    Label("\(love)", systemImage: "heart.fill")
                }
                if laugh > 0 {
                    Label("\(laugh)", systemImage: "face.smiling.inverse")
                }
                if more > 0 {
                    Label(moreText, systemImage: "bubble.left.fill")
                }
                Spacer(minLength: 0)
            }
            .font(HF.Typeface.caption)
            .foregroundStyle(HF.Palette.ember)
            .padding(.top, HF.Space.s)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary)
        }
    }

    private static func reactionSummary(love: Int, laugh: Int, moreText: String?) -> String {
        var parts: [String] = []
        if love > 0 { parts.append(love == 1 ? "1 heart" : "\(love) hearts") }
        if laugh > 0 { parts.append(laugh == 1 ? "1 laugh" : "\(laugh) laughs") }
        if let moreText { parts.append(moreText) }
        return parts.joined(separator: ", ")
    }

    private var firstHereCard: some View {
        HFCard {
            HStack(alignment: .top, spacing: HF.Space.m) {
                Image(systemName: "sparkles")
                    .font(HF.Typeface.bodyBold)
                    .foregroundStyle(HF.Palette.flame)
                    .accessibilityHidden(true)
                Text("You're the first one here. Everyone else's answers will show up as they play.")
                    .font(HF.Typeface.body)
                    .foregroundStyle(HF.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: "New" pills

    /// Anyone this phone hasn't shown before for this round gets a "New" pill for as long as
    /// this screen stays open; then they're marked seen.
    private func refreshSeen() {
        let roundID = session.round.roundID
        let myID = session.context.myID
        let others = Set(session.round.entries.keys.filter { $0 != myID })
        let seen = FiresideSeenStore.seenIDs(roundID: roundID)
        newIDs.formUnion(others.subtracting(seen))
        FiresideSeenStore.markSeen(others, roundID: roundID)
    }
}
