import SwiftUI

/// Play phase. The model is created on first appear (not in `init`) so nothing
/// main-actor-isolated runs while SwiftUI builds the view value.
struct DeepCutsPlayView: View {
    let session: GameSession
    @State private var model: DeepCutsPlayModel? = nil

    init(session: GameSession) {
        self.session = session
    }

    var body: some View {
        ZStack {
            HF.Palette.background.ignoresSafeArea()
            if let model {
                DeepCutsPlayContent(model: model)
            }
        }
        .onAppear {
            guard model == nil else { return }
            let fresh = DeepCutsPlayModel(session: session)
            model = fresh
            fresh.start()
        }
    }
}

/// Layout, top to bottom: title row · question card (with the sinking gauge) · timer · answer field.
/// Card, timer and field sit together at the bottom so an iPhone SE with the keyboard up
/// in the expanded Messages panel still shows all three; the ScrollView keeps the field in view.
private struct DeepCutsPlayContent: View {
    @Bindable var model: DeepCutsPlayModel
    @FocusState private var fieldFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let inputAnchor = "deepcuts.input"

    init(model: DeepCutsPlayModel) {
        self.model = model
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: HF.Space.m) {
                    titleRow
                    questionCard
                    VStack(spacing: HF.Space.s) {
                        TurnTimerBar(timer: model.timer, tint: DeepCutsStyle.foam)
                        inputRow
                    }
                    .id(Self.inputAnchor)
                }
                .padding(HF.Space.m)
            }
            .scrollDismissesKeyboard(.never)
            .onChange(of: model.index) {
                scrollToInput(proxy)
            }
            .onChange(of: fieldFocused) {
                if fieldFocused { scrollToInput(proxy) }
            }
        }
        .onAppear { fieldFocused = true }
        .onChange(of: model.input) {
            if model.input.count > DeepCutsGame.maxAnswerLength {
                model.input = String(model.input.prefix(DeepCutsGame.maxAnswerLength))
            }
        }
        .sensoryFeedback(.selection, trigger: model.answeredCount)
    }

    // MARK: Title row

    private var titleRow: some View {
        HStack(alignment: .center, spacing: HF.Space.s) {
            Text(DeepCutsGame.info.title)
                .font(HF.Typeface.display)
                .foregroundStyle(HF.Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: HF.Space.s)
            DeepCutsDiveLog(tiers: model.logTiers, current: model.feedback == nil ? model.index : nil)
            HStack(spacing: HF.Space.xs) {
                Image(systemName: "arrow.down")
                Text("\(model.depth) m")
                    .contentTransition(.numericText())
            }
            .font(HF.Typeface.number)
            .foregroundStyle(DeepCutsStyle.foam)
            .animation(reduceMotion ? nil : Animation.snappy, value: model.depth)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Depth so far")
            .accessibilityValue("\(model.depth) metres")
        }
    }

    // MARK: Question card

    private var questionCard: some View {
        HStack(alignment: .top, spacing: HF.Space.m) {
            VStack(alignment: .leading, spacing: HF.Space.s) {
                Text("QUESTION \(min(model.index + 1, max(model.total, 1))) OF \(model.total)")
                    .font(DeepCutsStyle.label)
                    .tracking(1.2)
                    .foregroundStyle(Color.white.opacity(0.75))
                Text(model.currentQuestion?.prompt ?? "")
                    .font(HF.Typeface.cardCopy)
                    .foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)
                feedbackArea
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
                    .padding(.top, HF.Space.xs)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            DeepCutsDepthGauge(depth: model.depth, maxDepth: DeepCutsGame.maxDepth, height: 120)
                .padding(.top, HF.Space.xs)
        }
        .padding(.horizontal, HF.Space.l)
        .padding(.vertical, HF.Space.m)
        .background(
            RoundedRectangle(cornerRadius: HF.Radius.card, style: .continuous)
                .fill(DeepCutsStyle.water)
        )
        .animation(reduceMotion ? nil : Animation.spring(response: 0.35, dampingFraction: 0.62), value: model.feedback)
    }

    @ViewBuilder
    private var feedbackArea: some View {
        if let feedback = model.feedback {
            if feedback.accepted {
                VStack(alignment: .leading, spacing: HF.Space.xs) {
                    Text(feedback.answer)
                        .font(HF.Typeface.bodyBold)
                        .foregroundStyle(Color.white)
                        .lineLimit(2)
                    HStack(spacing: HF.Space.s) {
                        DeepCutsTierBadge(tier: feedback.tier)
                        Text("+\(feedback.points) m")
                            .font(DeepCutsStyle.number)
                            .foregroundStyle(DeepCutsStyle.tierColor(feedback.tier))
                    }
                }
                .accessibilityElement(children: .combine)
                .transition(.scale(scale: 0.6, anchor: .leading).combined(with: .opacity))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: HF.Space.s) {
                    Image(systemName: feedback.timedOut ? "timer" : "questionmark.circle")
                    Text(missMessage(feedback))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(HF.Typeface.body)
                .foregroundStyle(Color.white.opacity(0.8))
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            }
        } else {
            Text("Rarer answers dive deeper.")
                .font(HF.Typeface.caption)
                .foregroundStyle(Color.white.opacity(0.7))
                .transition(.opacity)
        }
    }

    private func missMessage(_ feedback: DeepCutsJudgement) -> String {
        if feedback.typed.isEmpty {
            return feedback.timedOut ? "Time’s up · 0 m" : "Skipped · 0 m"
        }
        return "“\(feedback.typed)” — not on our list · 0 m"
    }

    // MARK: Answer field

    private var inputRow: some View {
        HStack(spacing: HF.Space.s) {
            TextField("", text: $model.input, prompt: Text("Your answer").foregroundStyle(HF.Palette.textMuted))
                .font(HF.Typeface.body)
                .foregroundStyle(HF.Palette.textPrimary)
                .textInputAutocapitalization(.words)
                .submitLabel(.go)
                .focused($fieldFocused)
                .onSubmit { dive() }
                .padding(.horizontal, HF.Space.m)
                .frame(minHeight: 52)
                .background(
                    RoundedRectangle(cornerRadius: HF.Radius.control, style: .continuous)
                        .fill(HF.Palette.surfaceRaised)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: HF.Radius.control, style: .continuous)
                        .strokeBorder(fieldFocused ? DeepCutsStyle.foam.opacity(0.6) : HF.Palette.hairline, lineWidth: 1)
                )
                .accessibilityLabel("Your answer")

            Button {
                dive()
            } label: {
                Image(systemName: "arrow.down")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(HF.Palette.ember))
            }
            .buttonStyle(.plain)
            .disabled(model.feedback != nil)
            .opacity(model.feedback != nil ? 0.5 : 1)
            .accessibilityLabel(model.input.trimmingCharacters(in: .whitespaces).isEmpty ? "Skip question" : "Dive with this answer")
        }
    }

    private func dive() {
        model.submit()
        fieldFocused = true
    }

    /// Waits for the keyboard to settle, then brings the timer and field into view.
    private func scrollToInput(_ proxy: ScrollViewProxy) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            withAnimation(.easeOut(duration: 0.25)) {
                proxy.scrollTo(Self.inputAnchor, anchor: .bottom)
            }
        }
    }
}
