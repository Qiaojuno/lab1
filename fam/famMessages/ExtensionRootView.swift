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

// MARK: - Game menu (opened from the + menu)

/// GamePigeon-style drawer: a grid of looping game previews, plus a random pick.
/// Works in the compact panel; tapping a tile expands and starts that game.
private struct ChatHomeView: View {
    let model: ExtensionModel
    var body: some View {
        let myID = FamStore.shared.data.myID
        let todays = model.todaysRounds
        let waiting = todays.filter { $0.entries[myID] == nil }
        let playedToday = Set(todays.filter { $0.entries[myID] != nil }.map(\.gameID))
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.m) {
                HStack(alignment: .center, spacing: HF.Space.s) {
                    Text("fam")
                        .font(HF.Typeface.screenTitle)
                        .foregroundStyle(HF.Palette.textPrimary)
                    Spacer(minLength: HF.Space.s)
                    StreakBadge(value: model.streak, title: model.family.streakMode.title)
                }
                ForEach(waiting, id: \.roundID) { round in
                    WaitingRow(info: GameCatalog.info(round.gameID)) { model.resume(round) }
                }
                Button { model.playRandom() } label: {
                    Label("Random game", systemImage: "dice.fill")
                }
                .buttonStyle(HFPrimaryButtonStyle())
                GameMenuGrid(games: model.menuGames, playedToday: playedToday) { model.play($0) }
            }
            .padding(HF.Space.m)
        }
        .scrollIndicators(.hidden)
    }
}

/// "Waiting for you": a round someone started that I haven't played yet.
private struct WaitingRow: View {
    let info: GameInfo
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: HF.Space.s) {
                Image(systemName: info.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(info.tint))
                Text("\(info.title) is waiting for you")
                    .font(HF.Typeface.bodyBold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(HF.Typeface.caption)
            }
            .foregroundStyle(HF.Palette.textPrimary)
            .padding(.horizontal, HF.Space.m)
            .frame(minHeight: HF.minTap)
            .background(RoundedRectangle(cornerRadius: HF.Radius.control, style: .continuous).fill(HF.Palette.surface))
        }
        .buttonStyle(.plain)
    }
}
