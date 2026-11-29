import Foundation
import UserNotifications

/// The host's daily nudges: one per game slot ("Tap to send today's game"), plus an evening
/// fallback if a game still hasn't gone out. Local notifications only — iOS stores and fires
/// them, no server. Content never includes anyone's answers.
enum HostReminders {
    static let prefix = "hf.host."
    static let daysAhead = 7                    // 7 days × up to 4 notifications stays well under iOS's 64 limit
    static let fallbackMinutes = 20 * 60 + 30   // 8:30 PM

    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func cancelAll() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    static func reschedule(minutes: [Int], gamesPerDay: Int, sentSlots: Set<String>) async {
        await cancelAll()
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let slots = Array(minutes.sorted().prefix(max(1, gamesPerDay)))
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: .now)

        for offset in 0..<daysAhead {
            guard let dayStart = calendar.date(byAdding: .day, value: offset, to: startOfToday) else { continue }
            let day = DayKey.today(dayStart)
            var unsent = 0

            for (slot, minute) in slots.enumerated() where !sentSlots.contains("\(day).\(slot)") {
                unsent += 1
                guard let fire = calendar.date(byAdding: .minute, value: minute, to: dayStart), fire > .now else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Today's fam game is ready"
                content.body = slots.count > 1 ? "Tap to send game \(slot + 1) to the family." : "Tap to send it to the family."
                content.sound = .default
                content.userInfo = ["slot": slot, "day": day]
                await add(center, id: "\(prefix)\(day).\(slot)", content: content, at: fire, calendar: calendar)
            }

            if unsent > 0,
               let fire = calendar.date(byAdding: .minute, value: max(fallbackMinutes, (slots.last ?? 0) + 60), to: dayStart),
               fire > .now {
                let content = UNMutableNotificationContent()
                content.title = "No game sent yet today"
                content.body = "Two taps and the family's playing."
                content.sound = .default
                content.userInfo = ["slot": -1, "day": day]
                await add(center, id: "\(prefix)fallback.\(day)", content: content, at: fire, calendar: calendar)
            }
        }
    }

    private static func add(_ center: UNUserNotificationCenter, id: String, content: UNMutableNotificationContent,
                            at date: Date, calendar: Calendar) async {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let request = UNNotificationRequest(identifier: id, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        try? await center.add(request)
    }
}
