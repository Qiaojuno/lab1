import SwiftUI

/// Everyone's dives, computed fresh from the round on each render (the "Only you"
/// bonus changes as more of the family plays). Only base scores are stored in entries.
struct DeepCutsScoreboard {
    struct Player: Identifiable {
        let id: String              // userID
        let name: String
        let isMe: Bool
        let entry: DeepCutsEntry
        let base: Int
        let bonus: Int
        let onlyIDs: Set<String>    // question IDs where nobody else gave this answer
        var total: Int { base + bonus }
    }

    let players: [Player]
    let questions: [DeepCutsQuestion]
    let bonusActive: Bool
    let myTyped: [String: String]   // question ID → what I typed for a miss (this phone only)

    var me: Player? { players.first { $0.isMe } }

    var markers: [DeepCutsDepthGauge.Marker] {
        players.map { player in
            DeepCutsDepthGauge.Marker(
                id: player.id, name: player.name, initial: DeepCutsText.initial(of: player.name),
                depth: player.total, isMe: player.isMe
            )
        }
    }

    @MainActor
    init(session: GameSession) {
        let decoded = session.entries(as: DeepCutsEntry.self)
        // The bonus only means something once someone else has played.
        let active = decoded.count >= 2

        var counts: [String: Int] = [:]
        for item in decoded {
            for i in item.value.distinctIndices where !item.value.a[i].isEmpty {
                counts[DeepCutsScoreboard.key(item.value.q[i], item.value.a[i]), default: 0] += 1
            }
        }

        var built: [Player] = []
        for item in decoded {
            var only = Set<String>()
            if active {
                for i in item.value.distinctIndices where !item.value.a[i].isEmpty {
                    if counts[DeepCutsScoreboard.key(item.value.q[i], item.value.a[i])] == 1 {
                        only.insert(item.value.q[i])
                    }
                }
            }
            built.append(Player(
                id: item.userID,
                name: item.isMe ? "You" : DeepCutsText.displayName(item.entry.name),
                isMe: item.isMe,
                entry: item.value,
                base: item.value.baseScore,
                bonus: only.count * DeepCutsGame.onlyYouBonus,
                onlyIDs: only
            ))
        }

        var questionIDs: [String] = DeepCutsBank.pick(seed: session.round.seed).map { $0.id }
        var typed: [String: String] = [:]
        if let mine = built.first(where: { $0.isMe }) {
            questionIDs = mine.entry.distinctIndices.map { mine.entry.q[$0] }
            let progress = DeepCutsProgressStore.load(roundID: session.round.roundID, userID: session.context.myID)
            for i in 0..<min(progress.count, mine.entry.count) where progress[i].t == 0 && !progress[i].typed.isEmpty {
                typed[mine.entry.q[i]] = progress[i].typed
            }
        }

        self.players = built
        self.questions = questionIDs.compactMap { DeepCutsBank.question(id: $0) }
        self.bonusActive = active
        self.myTyped = typed
    }

    private static func key(_ questionID: String, _ answer: String) -> String {
        questionID + "|" + AnswerNormalizer.singular(AnswerNormalizer.normalize(answer))
    }
}

/// Reveal phase: my depth + the family gauge, everyone's totals with reactions,
/// then each question's answers side by side.
struct DeepCutsRevealView: View {
    let session: GameSession

    var body: some View {
        let board = DeepCutsScoreboard(session: session)
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.l) {
                GameHeader(info: DeepCutsGame.info, subtitle: "Today’s dive")
                heroCard(board)
                familySection(board)
                questionSection(board)
                WaitingFooter(session: session)
                LikePrompt(session: session)
            }
            .padding(HF.Space.m)
        }
        .background(HF.Palette.background.ignoresSafeArea())
    }

    // MARK: Hero

    private func heroCard(_ board: DeepCutsScoreboard) -> some View {
        let total = board.me?.total ?? 0
        let bonus = board.me?.bonus ?? 0
        return HStack(alignment: .top, spacing: HF.Space.m) {
            VStack(alignment: .leading, spacing: HF.Space.s) {
                Text("YOU DOVE")
                    .font(DeepCutsStyle.label)
                    .foregroundStyle(Color.white.opacity(0.75))
                Text("\(total) m")
                    .font(DeepCutsStyle.heroNumber)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(DeepCutsStyle.diverTitle(for: total))
                    .font(HF.Typeface.cardCopy)
                    .foregroundStyle(Color.white)
                if bonus > 0 {
                    HFPill(text: "+\(bonus) m only-you bonus", symbol: "sparkles", tint: HF.Palette.flame)
                } else if !board.bonusActive {
                    Text("Only-you bonuses (+\(DeepCutsGame.onlyYouBonus) m) appear once someone else dives.")
                        .font(HF.Typeface.caption)
                        .foregroundStyle(Color.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            DeepCutsDepthGauge(depth: total, maxDepth: DeepCutsGame.maxDepth, height: 176,
                               markers: board.markers, showsScale: true)
        }
        .padding(HF.Space.l)
        .background(
            RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous)
                .fill(DeepCutsStyle.water)
        )
    }

    // MARK: Family

    private func familySection(_ board: DeepCutsScoreboard) -> some View {
        VStack(alignment: .leading, spacing: HF.Space.s) {
            Text("The family")
                .font(HF.Typeface.heading)
                .foregroundStyle(HF.Palette.textPrimary)
            ForEach(board.players) { player in
                HFCard {
                    VStack(alignment: .leading, spacing: HF.Space.m) {
                        HStack(alignment: .firstTextBaseline, spacing: HF.Space.s) {
                            VStack(alignment: .leading, spacing: HF.Space.xs) {
                                Text(player.name)
                                    .font(HF.Typeface.bodyBold)
                                    .foregroundStyle(HF.Palette.textPrimary)
                                    .lineLimit(1)
                                Text(DeepCutsStyle.diverTitle(for: player.total))
                                    .font(HF.Typeface.caption)
                                    .foregroundStyle(HF.Palette.textSecondary)
                            }
                            Spacer(minLength: HF.Space.s)
                            VStack(alignment: .trailing, spacing: HF.Space.xs) {
                                Text("\(player.total) m")
                                    .font(HF.Typeface.number)
                                    .foregroundStyle(player.isMe ? HF.Palette.ember : HF.Palette.textPrimary)
                                if player.bonus > 0 {
                                    Text("\(player.base) + \(player.bonus) bonus")
                                        .font(HF.Typeface.caption)
                                        .foregroundStyle(HF.Palette.textSecondary)
                                        .monospacedDigit()
                                }
                            }
                        }
                        DeepCutsDiveLog(tiers: board.questions.map { question in
                            player.entry.index(of: question.id).map { player.entry.t[$0] }
                        })
                        if !player.isMe {
                            ReactionBar(session: session, targetID: player.id)
                        }
                    }
                }
            }
        }
    }

    // MARK: Questions

    private func questionSection(_ board: DeepCutsScoreboard) -> some View {
        VStack(alignment: .leading, spacing: HF.Space.s) {
            Text("Answer by answer")
                .font(HF.Typeface.heading)
                .foregroundStyle(HF.Palette.textPrimary)
            ForEach(board.questions) { question in
                HFCard {
                    VStack(alignment: .leading, spacing: HF.Space.m) {
                        Text(question.prompt)
                            .font(DeepCutsStyle.prompt)
                            .foregroundStyle(HF.Palette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(board.players) { player in
                            answerRow(player: player, question: question, board: board)
                        }
                    }
                }
            }
        }
    }

    private func answerRow(player: DeepCutsScoreboard.Player, question: DeepCutsQuestion,
                           board: DeepCutsScoreboard) -> some View {
        let index = player.entry.index(of: question.id)
        let answer: String? = index.map { player.entry.a[$0] }
        let tier = index.map { player.entry.t[$0] } ?? 0
        let isOnly = player.onlyIDs.contains(question.id)
        let who: String = player.isMe ? "Only you" : "Only " + String(player.name.prefix(12))
        let onlyLabel: String = who + " · +\(DeepCutsGame.onlyYouBonus) m"

        return HStack(alignment: .top, spacing: HF.Space.s) {
            VStack(alignment: .leading, spacing: HF.Space.xs) {
                Text(player.name)
                    .font(HF.Typeface.caption)
                    .foregroundStyle(HF.Palette.textSecondary)
                    .lineLimit(1)
                Text(answerText(answer, player: player, questionID: question.id, board: board))
                    .font(tier > 0 ? HF.Typeface.bodyBold : HF.Typeface.body)
                    .foregroundStyle(tier > 0 ? HF.Palette.textPrimary : HF.Palette.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                if isOnly {
                    HFPill(text: onlyLabel, symbol: "sparkles", tint: HF.Palette.flame)
                }
            }
            Spacer(minLength: HF.Space.s)
            if tier > 0 {
                VStack(alignment: .trailing, spacing: HF.Space.xs) {
                    DeepCutsTierBadge(tier: tier, showsName: false)
                    Text("+\(DeepCutsGame.points(forTier: tier)) m")
                        .font(DeepCutsStyle.smallNumber)
                        .foregroundStyle(DeepCutsStyle.tierColor(tier))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func answerText(_ answer: String?, player: DeepCutsScoreboard.Player,
                            questionID: String, board: DeepCutsScoreboard) -> String {
        guard let answer else { return "Had a different question" }
        if !answer.isEmpty { return answer }
        if player.isMe, let typed = board.myTyped[questionID] {
            return "“\(typed)” — not on our list"
        }
        return "Not on our list"
    }
}
