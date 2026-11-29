import SwiftUI

// Onboarding. Host: name → start → pick family → Send (creates the fam chat) → reminder times.
// Family member: name → "I was added" → done (iMessage already notifies them).

private struct StepLayout<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HF.Space.l) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(HF.Palette.flame)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: HF.Space.s) {
                    Text(title)
                        .font(HF.Typeface.display)
                        .foregroundStyle(HF.Palette.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(HF.Typeface.body)
                            .foregroundStyle(HF.Palette.textSecondary)
                    }
                }
                content
            }
            .padding(HF.Space.l)
            .padding(.top, HF.Space.xl)
        }
    }
}

struct NameStep: View {
    let model: AppModel
    @State private var name = ""

    var body: some View {
        StepLayout(title: "What does your family call you?",
                   subtitle: "It's shown next to your answers. Nothing else about you is needed.") {
            TextField("Mom, Dad, Nicholas…", text: $name)
                .textContentType(.givenName)
                .font(HF.Typeface.body)
                .padding(HF.Space.m)
                .background(RoundedRectangle(cornerRadius: HF.Radius.control).fill(HF.Palette.surfaceRaised))
                .onSubmit { model.saveName(name) }
            Button("Continue") { model.saveName(name) }
                .buttonStyle(HFPrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }
}

struct RoleStep: View {
    let model: AppModel

    var body: some View {
        StepLayout(title: "How are you joining?") {
            roleCard(title: "Start our fam",
                     detail: "You pick the family and send each day's game. Two taps a day.",
                     symbol: "flame", tint: HF.Palette.ember) { model.chooseRole(host: true) }
            roleCard(title: "I was added to a fam chat",
                     detail: "Just tap the game bubble in the chat to play.",
                     symbol: "bubble.left.and.bubble.right", tint: HF.Palette.deepCuts) { model.chooseRole(host: false) }
        }
    }

    private func roleCard(title: String, detail: String, symbol: String, tint: Color,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: HF.Space.s) {
                Image(systemName: symbol).font(.system(size: 24, weight: .semibold))
                Text(title).font(HF.Typeface.cardCopy).multilineTextAlignment(.leading)
                Text(detail).font(HF.Typeface.caption).opacity(0.85).multilineTextAlignment(.leading)
            }
            .foregroundStyle(.white)
            .padding(HF.Space.l)
            .frame(maxWidth: .infinity, minHeight: 160, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous).fill(tint))
        }
        .buttonStyle(.plain)
    }
}

struct FamilyStep: View {
    let model: AppModel

    var body: some View {
        StepLayout(title: "Who's in the family?",
                   subtitle: "fam makes a new group chat with these people. Everyone needs an iPhone with iMessage.") {
            if !model.family.isEmpty {
                HFCard {
                    VStack(alignment: .leading, spacing: HF.Space.s) {
                        ForEach(model.family, id: \.handle) { person in
                            HStack {
                                Image(systemName: "person.crop.circle.fill")
                                    .foregroundStyle(HF.Palette.textSecondary)
                                Text(person.name).foregroundStyle(HF.Palette.textPrimary)
                                Spacer()
                            }
                            .font(HF.Typeface.body)
                            .frame(minHeight: 32)
                        }
                    }
                }
            }
            Button(model.family.isEmpty ? "Choose family members" : "Change family members") {
                ContactPickerPresenter.present { picked in model.setFamily(picked) }
            }
            .buttonStyle(HFPrimaryButtonStyle(tint: HF.Palette.surfaceRaised))

            if !model.family.isEmpty {
                Button("Create the fam chat") { model.sendNextGame(slot: 0) }
                    .buttonStyle(HFPrimaryButtonStyle())
                Text("Next you'll see a message with today's game. Tap Send — that creates the chat. Keep the chat unnamed so daily games always land in it.")
                    .font(HF.Typeface.caption)
                    .foregroundStyle(HF.Palette.textSecondary)
            }
        }
    }
}

struct RemindersStep: View {
    let model: AppModel

    var body: some View {
        StepLayout(title: "When should we remind you?",
                   subtitle: "You'll get a nudge to send each game. Tap it, then tap Send.") {
            ReminderSettings(model: model)
            Button("Turn on reminders") { Task { await model.enableReminders() } }
                .buttonStyle(HFPrimaryButtonStyle())
        }
    }
}

struct MemberReadyStep: View {
    let model: AppModel

    var body: some View {
        StepLayout(title: "You're all set.",
                   subtitle: "Open the fam chat in Messages and tap today's game bubble. Your results unlock the moment you've played.") {
            Button("Done") { model.finishMemberSetup() }
                .buttonStyle(HFPrimaryButtonStyle())
        }
    }
}

/// Games-per-day stepper + one time per game. Shared by onboarding and Home.
struct ReminderSettings: View {
    let model: AppModel

    var body: some View {
        let perDay = model.familyState.gamesPerDay
        HFCard {
            VStack(alignment: .leading, spacing: HF.Space.m) {
                Stepper(value: Binding(get: { perDay },
                                       set: { value in model.updateSettings { $0.gamesPerDay = value } }),
                        in: 1...3) {
                    Text(perDay == 1 ? "1 game a day" : "\(perDay) games a day")
                        .font(HF.Typeface.bodyBold)
                        .foregroundStyle(HF.Palette.textPrimary)
                }
                ForEach(0..<perDay, id: \.self) { slot in
                    DatePicker(perDay == 1 ? "Reminder" : "Game \(slot + 1)",
                               selection: timeBinding(slot),
                               displayedComponents: .hourAndMinute)
                        .font(HF.Typeface.body)
                        .foregroundStyle(HF.Palette.textPrimary)
                }
            }
        }
    }

    private func timeBinding(_ slot: Int) -> Binding<Date> {
        Binding(
            get: {
                let minutes = slot < model.data.reminderMinutes.count
                    ? model.data.reminderMinutes[slot]
                    : (model.data.reminderMinutes.last ?? 19 * 60) + 120 * (slot + 1 - model.data.reminderMinutes.count)
                let clamped = min(max(minutes, 0), 24 * 60 - 1)
                return Calendar.current.date(bySettingHour: clamped / 60, minute: clamped % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                model.setReminder(slot: slot, minutes: (parts.hour ?? 19) * 60 + (parts.minute ?? 0))
            }
        )
    }
}
