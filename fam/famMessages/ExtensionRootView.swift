import SwiftUI

/// Everything the chat panel shows: name prompt, notices, today's home, or the game.
struct ExtensionRootView: View {
    @Bindable var model: ExtensionModel

    var body: some View {
        ZStack {
            HF.Palette.background.ignoresSafeArea()
            VStack(spacing: 0) {
                NoticeBanner(model: model)
                if model.isExpanded && model.needsName {
                    NameEntryView(model: model)
                } else if let session = model.session {
                    if model.isExpanded {
                        GameScreen(session: session)
                        if model.hasUnsentReactions {
                            Button("Send reactions") { model.sendReactions() }
                                .buttonStyle(HFPrimaryButtonStyle())
                                .padding(.horizontal, HF.Space.m)
                                .padding(.vertical, HF.Space.s)
                        }
                    } else {
                        CompactRoundCard(session: session) {
                            model.requestExpand()
                        }
                    }
                } else {
                    ChatHomeView(model: model)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Notices

private struct NoticeBanner: View {
    let model: ExtensionModel

    var body: some View {
        switch model.notice {
        case .none:
            EmptyView()
        case .resend:
            banner("Your answer didn't reach everyone.", symbol: "arrow.triangle.2.circlepath",
                   action: "Resend") { model.resend() }
        case .newerVersion:
            banner("This game needs the latest version of fam. Update from the App Store.", symbol: "arrow.down.app")
        case .unreadable:
            banner("This bubble couldn't be opened.", symbol: "exclamationmark.triangle")
        case .sendFailed:
            banner("Couldn't send — try again.", symbol: "exclamationmark.triangle")
        }
    }

    private func banner(_ text: String, symbol: String, action: String? = nil,
                        perform: @escaping () -> Void = {}) -> some View {
        HStack(spacing: HF.Space.s) {
            Image(systemName: symbol)
            Text(text).font(HF.Typeface.caption)
            Spacer(minLength: 0)
            if let action {
                Button(action, action: perform)
                    .font(HF.Typeface.caption.weight(.bold))
                    .foregroundStyle(HF.Palette.ember)
                    .frame(minHeight: HF.minTap)
            }
        }
        .foregroundStyle(HF.Palette.textPrimary)
        .padding(.horizontal, HF.Space.m)
        .padding(.vertical, HF.Space.xs)
        .background(HF.Palette.surfaceRaised)
    }
}

// MARK: - Name

private struct NameEntryView: View {
    let model: ExtensionModel
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: HF.Space.m) {
            Text("What does your family call you?")
                .font(HF.Typeface.display)
                .foregroundStyle(HF.Palette.textPrimary)
            TextField("Mom, Dad, Nicholas…", text: $name)
                .textContentType(.givenName)
                .submitLabel(.done)
                .font(HF.Typeface.body)
                .padding(HF.Space.m)
                .background(RoundedRectangle(cornerRadius: HF.Radius.control).fill(HF.Palette.surfaceRaised))
                .onSubmit { model.saveName(name) }
            Button("Continue") { model.saveName(name) }
                .buttonStyle(HFPrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            Spacer()
        }
        .padding(HF.Space.l)
    }
}

// MARK: - Compact

/// The small panel above the keyboard. Typing isn't possible here, so it only expands.
private struct CompactRoundCard: View {
    let session: GameSession
    let expand: () -> Void

    var body: some View {
        let info = GameCatalog.info(session.round.gameID)
        VStack(alignment: .leading, spacing: HF.Space.s) {
            HStack {
                Image(systemName: info.symbol)
                Text(info.title).font(HF.Typeface.heading)
                Spacer()
                HFPill(text: "\(session.playedCount) of \(session.context.participantCount) played")
            }
            .foregroundStyle(.white)
            Text(info.tagline)
                .font(HF.Typeface.cardCopy)
                .foregroundStyle(.white)
                .lineLimit(2)
            Spacer(minLength: 0)
            Button(session.hasPlayed ? "See results" : "Play", action: expand)
                .buttonStyle(HFPrimaryButtonStyle(tint: .black.opacity(0.35)))
        }
        .padding(HF.Space.m)
        .background(RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous).fill(info.tint))
        .padding(HF.Space.m)
    }
}

// MARK: - Home (opened from the + menu)

private struct ChatHomeView: View {
    let model: ExtensionModel

    var body: some View {
        let todays = model.todaysRounds
        let unfinished = todays.contains { $0.entries[FamStore.shared.data.myID] == nil }
        VStack(alignment: .leading, spacing: HF.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("fam")
                    .font(HF.Typeface.screenTitle)
                    .foregroundStyle(HF.Palette.textPrimary)
                Spacer()
                StreakBadge(value: model.streak, title: model.family.streakMode.title)
            }
            HFCard {
                VStack(alignment: .leading, spacing: HF.Space.s) {
                    Text(headline(todays: todays, unfinished: unfinished))
                        .font(HF.Typeface.cardCopy)
                        .foregroundStyle(HF.Palette.textPrimary)
                    Text("Everyone plays on their own time. Results unlock once you've played.")
                        .font(HF.Typeface.caption)
                        .foregroundStyle(HF.Palette.textSecondary)
                }
            }
            Button(buttonTitle(todays: todays, unfinished: unfinished)) { model.startToday() }
                .buttonStyle(HFPrimaryButtonStyle())
            Spacer(minLength: 0)
        }
        .padding(HF.Space.m)
    }

    private func headline(todays: [RoundState], unfinished: Bool) -> String {
        if todays.isEmpty { return "No game yet today." }
        if unfinished { return "Today's game is waiting for you." }
        return "You've played today's games."
    }

    private func buttonTitle(todays: [RoundState], unfinished: Bool) -> String {
        if todays.isEmpty { return "Start today's game" }
        if unfinished { return "Play today's game" }
        return "Play a bonus game"
    }
}
