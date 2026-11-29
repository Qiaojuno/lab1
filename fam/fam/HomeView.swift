import SwiftUI

/// Home hub, styled after the references: big title + streak, a hero "Today" card,
/// a row of saturated game cards, then settings.
struct HomeView: View {
    let model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.l) {
                HStack(alignment: .firstTextBaseline) {
                    Text("fam")
                        .font(HF.Typeface.screenTitle)
                        .foregroundStyle(HF.Palette.textPrimary)
                    Spacer()
                    StreakBadge(value: model.streak, title: model.familyState.streakMode.title)
                }

                if model.isHost { HostTodayCard(model: model) } else { MemberTodayCard() }

                SectionTitle(text: "Games")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: HF.Space.m) {
                        ForEach(GameID.allCases) { id in
                            GameTile(info: GameCatalog.info(id),
                                     isOn: model.familyState.enabledGames.contains(id),
                                     canToggle: model.isHost) {
                                toggle(id)
                            }
                        }
                    }
                }
                .scrollClipDisabled()

                if model.isHost {
                    SectionTitle(text: "Schedule")
                    ReminderSettings(model: model)
                    SectionTitle(text: "Streak")
                    StreakSettings(model: model)
                    SectionTitle(text: "Family")
                    FamilySettings(model: model)
                } else {
                    SectionTitle(text: "How it works")
                    HFCard {
                        Text("A game lands in the fam chat each day. Play whenever you're free — your clock only runs on your turn — and everyone's results unlock once you've played.")
                            .font(HF.Typeface.body)
                            .foregroundStyle(HF.Palette.textSecondary)
                    }
                }
            }
            .padding(HF.Space.m)
        }
        .background(HF.Palette.background)
    }

    private func toggle(_ id: GameID) {
        model.updateSettings { state in
            if let index = state.enabledGames.firstIndex(of: id) {
                if state.enabledGames.count > 1 { state.enabledGames.remove(at: index) }   // keep at least one
            } else {
                state.enabledGames.append(id)
            }
        }
    }
}

private struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(HF.Typeface.heading)
            .foregroundStyle(HF.Palette.textPrimary)
            .padding(.top, HF.Space.s)
    }
}

private struct HostTodayCard: View {
    let model: AppModel

    var body: some View {
        let sent = model.todaySentCount
        let planned = model.familyState.gamesPerDay
        VStack(alignment: .leading, spacing: HF.Space.m) {
            HStack {
                HFPill(text: "Today", symbol: "sun.max.fill")
                Spacer()
                HFPill(text: "\(min(sent, planned)) of \(planned) sent")
            }
            Text(model.allSentToday ? "Today's games are out." : "Send today's game to the family.")
                .font(HF.Typeface.cardCopy)
                .foregroundStyle(.white)
            Button(model.allSentToday ? "Send a bonus game" : "Send to family") { model.sendNextGame() }
                .buttonStyle(HFPrimaryButtonStyle(tint: .black.opacity(0.35)))
        }
        .padding(HF.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous).fill(HF.Palette.ember))
    }
}

private struct MemberTodayCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: HF.Space.s) {
            HFPill(text: "Today", symbol: "sun.max.fill")
            Text("Today's game is in the fam chat.")
                .font(HF.Typeface.cardCopy)
                .foregroundStyle(.white)
            Text("Open Messages and tap the game bubble to play.")
                .font(HF.Typeface.caption)
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(HF.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous).fill(HF.Palette.ember))
    }
}

/// Saturated game card with an On/Off pill (host can toggle).
private struct GameTile: View {
    let info: GameInfo
    let isOn: Bool
    let canToggle: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: HF.Space.s) {
            HStack {
                Image(systemName: info.symbol)
                    .font(.system(size: 26, weight: .semibold))
                Spacer()
                if canToggle {
                    Button(action: toggle) {
                        HFPill(text: isOn ? "On" : "Off", symbol: isOn ? "checkmark" : "pause.fill")
                            .frame(minHeight: HF.minTap)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(info.title) \(isOn ? "on" : "off")")
                    .accessibilityHint("Turns this game \(isOn ? "off" : "on") for the family")
                } else if !isOn {
                    HFPill(text: "Off", symbol: "pause.fill")
                }
            }
            Spacer(minLength: 0)
            Text(info.title.lowercased())
                .font(HF.Typeface.caption)
                .opacity(0.85)
            Text(info.tagline)
                .font(HF.Typeface.cardCopy)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(.white)
        .padding(HF.Space.m)
        .frame(width: 200, height: 220, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous).fill(info.tint))
        .opacity(isOn ? 1 : 0.45)
        .animation(.easeOut(duration: 0.2), value: isOn)
    }
}

private struct StreakSettings: View {
    let model: AppModel

    var body: some View {
        let mode = model.familyState.streakMode
        HFCard {
            VStack(alignment: .leading, spacing: HF.Space.s) {
                Picker("Streak style", selection: Binding(get: { mode },
                                                          set: { value in model.updateSettings { $0.streakMode = value } })) {
                    ForEach(StreakMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .tint(HF.Palette.ember)
                Text(mode.detail)
                    .font(HF.Typeface.caption)
                    .foregroundStyle(HF.Palette.textSecondary)
            }
        }
    }
}

private struct FamilySettings: View {
    let model: AppModel

    var body: some View {
        HFCard {
            VStack(alignment: .leading, spacing: HF.Space.s) {
                Text(model.family.isEmpty ? "No family picked yet" : model.family.map(\.name).joined(separator: ", "))
                    .font(HF.Typeface.body)
                    .foregroundStyle(HF.Palette.textPrimary)
                Button("Change family members") {
                    ContactPickerPresenter.present { picked in model.setFamily(picked) }
                }
                .font(HF.Typeface.bodyBold)
                .foregroundStyle(HF.Palette.ember)
                .frame(minHeight: HF.minTap)
                Text("Changing members means the next game starts a new group chat.")
                    .font(HF.Typeface.caption)
                    .foregroundStyle(HF.Palette.textSecondary)
            }
        }
    }
}
