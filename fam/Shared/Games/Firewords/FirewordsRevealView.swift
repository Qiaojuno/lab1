import SwiftUI

/// After I've played: today's word turns over tile by tile, then my board,
/// then everyone's colour-only grids (me first), reactions, who's still to play, and the vote.
@MainActor
struct FirewordsRevealView: View {
    let session: GameSession
    /// My letters from this sitting; empty after a reopen (then my board shows colours only).
    let myGuesses: [String]

    @State private var answerShown = false

    private let answerTile: CGFloat = 52
    private let myTile: CGFloat = 32

    init(session: GameSession, myGuesses: [String]) {
        self.session = session
        self.myGuesses = myGuesses
    }

    var body: some View {
        let people = session.entries(as: FirewordsEntry.self)
        let mine = people.first(where: { $0.isMe })
        let answer = Array(FirewordsGame.answer(seed: session.round.seed))
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.l) {
                GameHeader(info: FirewordsGame.info, subtitle: "Today's results")
                answerCard(answer: answer, mine: mine)
                familySection(people)
                WaitingFooter(session: session)
                LikePrompt(session: session)
            }
            .padding(HF.Space.m)
        }
        .scrollIndicators(.hidden)
        // `.task` runs after the first frame, so the tiles are drawn face-down before they flip.
        .task { answerShown = true }
    }

    // MARK: Today's word + my board

    private func answerCard(answer: [Character], mine: DecodedEntry<FirewordsEntry>?) -> some View {
        HFCard {
            VStack(alignment: .leading, spacing: HF.Space.m) {
                Text("TODAY'S WORD")
                    .font(HF.Typeface.caption)
                    .tracking(1.2)
                    .foregroundStyle(HF.Palette.textSecondary)

                HStack(spacing: FirewordsLayout.tileGap) {
                    ForEach(0..<answer.count, id: \.self) { index in
                        FirewordsTile(
                            letter: answer[index],
                            mark: answerShown ? FirewordsMark.correct : nil,
                            size: answerTile,
                            flipDelay: 0.35 + Double(index) * FirewordsTiming.flipStagger,
                            hidesLetterUntilScored: true
                        )
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Today's word: \(String(answer))")

                VStack(alignment: .leading, spacing: HF.Space.xs) {
                    Text(headline(mine?.value))
                        .font(HF.Typeface.cardCopy)
                        .foregroundStyle(HF.Palette.textPrimary)
                    if let mine {
                        Text("\(FirewordsFormat.clock(mine.entry.elapsed)) on your clock")
                            .font(HF.Typeface.caption)
                            .foregroundStyle(HF.Palette.textSecondary)
                    }
                }

                if let rows = mine?.value.rows, !rows.isEmpty, myGuesses.count == rows.count {
                    myBoard(rows: rows)
                }
            }
        }
    }

    private func myBoard(rows: [[FirewordsMark]]) -> some View {
        VStack(alignment: .leading, spacing: HF.Space.xs) {
            ForEach(0..<rows.count, id: \.self) { row in
                let letters = Array(myGuesses[row])
                HStack(spacing: HF.Space.xs) {
                    ForEach(0..<FirewordsGame.wordLength, id: \.self) { col in
                        FirewordsTile(
                            letter: col < letters.count ? letters[col] : nil,
                            mark: rows[row][col],
                            size: myTile
                        )
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(FirewordsSpeech.row(row, letters: letters, marks: rows[row]))
            }
        }
        .padding(.top, HF.Space.xs)
    }

    private func headline(_ entry: FirewordsEntry?) -> String {
        guard let entry else { return "Here's today's word." }
        let used = entry.usedGuesses
        if entry.isSolved {
            return used == 1 ? "First try. Wow." : "Got it in \(used)."
        }
        return used < FirewordsGame.maxGuesses ? "The clock won this one." : "Not this time."
    }

    // MARK: Everyone

    private func familySection(_ people: [DecodedEntry<FirewordsEntry>]) -> some View {
        VStack(alignment: .leading, spacing: HF.Space.s) {
            Text("The family")
                .font(HF.Typeface.heading)
                .foregroundStyle(HF.Palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(people, id: \.userID) { person in
                personCard(person)
            }
        }
    }

    private func personCard(_ person: DecodedEntry<FirewordsEntry>) -> some View {
        let entry = person.value
        return HFCard {
            VStack(alignment: .leading, spacing: HF.Space.m) {
                HStack(alignment: .center, spacing: HF.Space.m) {
                    FirewordsMiniGrid(rows: entry.rows)
                    VStack(alignment: .leading, spacing: HF.Space.xs) {
                        Text(FirewordsFormat.name(person.name))
                            .font(HF.Typeface.bodyBold)
                            .foregroundStyle(HF.Palette.textPrimary)
                            .lineLimit(1)
                        Text(Self.status(entry))
                            .font(HF.Typeface.caption)
                            .foregroundStyle(HF.Palette.textSecondary)
                        Label(FirewordsFormat.clock(person.entry.elapsed), systemImage: "timer")
                            .font(HF.Typeface.caption)
                            .foregroundStyle(HF.Palette.textMuted)
                    }
                    Spacer(minLength: 0)
                }
                if !person.isMe {
                    ReactionBar(session: session, targetID: person.userID)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    static func status(_ entry: FirewordsEntry) -> String {
        let used = entry.usedGuesses
        if entry.isSolved {
            return used == 1 ? "Solved in 1 guess" : "Solved in \(used) guesses"
        }
        return used < FirewordsGame.maxGuesses ? "Out of time" : "Not this time"
    }
}
