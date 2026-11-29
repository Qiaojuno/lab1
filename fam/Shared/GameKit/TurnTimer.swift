import Foundation
import Observation
import SwiftUI

/// The clock only runs during your own turn. Its start time is saved on this phone,
/// so closing and reopening the game doesn't reset it.
@Observable
@MainActor
final class TurnTimer {
    let limit: TimeInterval
    private(set) var remaining: TimeInterval
    private(set) var isRunning = false

    private let key: String
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored var onExpire: () -> Void = {}

    /// `key` must be unique per turn, e.g. "\(roundID).\(myID).\(phase)".
    init(limit: TimeInterval, key: String) {
        self.limit = limit
        self.key = TurnTimer.keyPrefix + key
        self.remaining = limit
    }

    var elapsed: TimeInterval { min(limit, limit - remaining) }
    var fraction: Double { limit > 0 ? max(0, remaining / limit) : 0 }

    func start() {
        guard !isRunning else { return }
        let defaults = UserDefaults.standard
        let startedAt: Date
        if let saved = defaults.object(forKey: key) as? Date {
            startedAt = saved
        } else {
            startedAt = Date()
            defaults.set(startedAt, forKey: key)
        }
        remaining = max(0, limit - Date().timeIntervalSince(startedAt))
        isRunning = true
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.remaining = max(0, self.limit - Date().timeIntervalSince(startedAt))
                if self.remaining <= 0 {
                    self.isRunning = false
                    self.task = nil
                    self.onExpire()
                    return
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    /// Stop when the player submits early. Keeps `remaining` so `elapsed` is accurate.
    func stop() {
        task?.cancel()
        task = nil
        isRunning = false
    }

    /// The turn is over: stop and forget the saved start time. `elapsed` stays readable.
    func clear() {
        stop()
        UserDefaults.standard.removeObject(forKey: key)
    }

    // MARK: Saved start times

    static let keyPrefix = "hf.turn."

    /// Forget one turn's start time. `key` is the same value passed to `init(limit:key:)`.
    static func clear(key: String) {
        UserDefaults.standard.removeObject(forKey: keyPrefix + key)
    }

    /// Drop start times older than `days` (rounds are only kept for 14 days anyway),
    /// plus anything under the prefix that isn't a date.
    static func prune(olderThan days: Int = 14, now: Date = .now) {
        let defaults = UserDefaults.standard
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        for (key, value) in defaults.dictionaryRepresentation() where key.hasPrefix(keyPrefix) {
            if let started = value as? Date, started >= cutoff { continue }
            defaults.removeObject(forKey: key)
        }
    }
}

/// Thin countdown bar with a mm:ss label. Turns ember in the last 25%.
struct TurnTimerBar: View {
    let timer: TurnTimer
    var tint: Color = HF.Palette.textPrimary

    var body: some View {
        HStack(spacing: HF.Space.s) {
            Image(systemName: "timer")
                .font(HF.Typeface.caption)
                .foregroundStyle(HF.Palette.textSecondary)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(HF.Palette.surfaceRaised)
                    Capsule()
                        .fill(timer.fraction < 0.25 ? HF.Palette.ember : tint)
                        .frame(width: proxy.size.width * timer.fraction)
                        .animation(.linear(duration: 0.1), value: timer.fraction)
                }
            }
            .frame(height: 6)
            Text(Self.format(timer.remaining))
                .font(HF.Typeface.number)
                .foregroundStyle(timer.fraction < 0.25 ? HF.Palette.ember : HF.Palette.textPrimary)
                .monospacedDigit()
                .frame(minWidth: 52, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Time left")
        .accessibilityValue("\(Int(timer.remaining.rounded(.up))) seconds")
    }

    static func format(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite else { return "0:00" }
        let s = Int(min(max(seconds, 0), 5_999).rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
