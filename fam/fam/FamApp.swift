import SwiftUI
import UIKit
import UserNotifications

@main
struct FamApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            AppRootView(model: model)
                .preferredColorScheme(.dark)
                .onAppear {
                    delegate.onOpenSlot = { slot in openSendSheet(slot) }
                    if let slot = delegate.pendingSlot {
                        delegate.pendingSlot = nil
                        openSendSheet(slot)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                    model.refresh()
                }
        }
    }

    /// Tapping a host reminder lands on the game menu; picking a game opens the send sheet.
    private func openSendSheet(_ slot: Int) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)   // let the window finish appearing
            model.refresh()
            model.pickGame(slot: slot >= 0 ? slot : nil)
        }
    }
}

/// Routes notification taps to the app.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var onOpenSlot: ((Int) -> Void)?
    var pendingSlot: Int?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let slot = response.notification.request.content.userInfo["slot"] as? Int ?? -1
        Task { @MainActor in
            if let open = self.onOpenSlot { open(slot) } else { self.pendingSlot = slot }
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

struct AppRootView: View {
    @Bindable var model: AppModel

    var body: some View {
        ZStack {
            HF.Palette.background.ignoresSafeArea()
            switch model.stage {
            case .name: NameStep(model: model)
            case .role: RoleStep(model: model)
            case .family: FamilyStep(model: model)
            case .reminders: RemindersStep(model: model)
            case .memberReady: MemberReadyStep(model: model)
            case .home: HomeView(model: model)
            }
        }
        .sheet(isPresented: $model.isPickingGame) {
            GameMenuSheet(model: model)
                .preferredColorScheme(.dark)
        }
        .alert("fam", isPresented: Binding(get: { model.alert != nil },
                                                set: { if !$0 { model.alert = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alert ?? "")
        }
    }
}
