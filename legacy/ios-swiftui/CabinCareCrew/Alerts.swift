import UIKit
import AudioToolbox
import UserNotifications

/// 새 요청 알림: 진동 + 알림음 + 상단 배너
enum Alerts {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    @MainActor
    static func newRequest(_ r: CabinRequest, sound: Bool) {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        if sound { AudioServicesPlaySystemSound(1007) }

        let content = UNMutableNotificationContent()
        content.title = "\(r.seat) · \(r.categoryLabel)"
        var body = r.item + (r.quantity > 1 ? " ×\(r.quantity)" : "")
        if let meal = r.meal { body += "\n🍽️ \(meal)" }
        if let note = r.note, !note.isEmpty { body += "\n💬 \(note)" }
        content.body = body
        content.threadIdentifier = "requests"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: r.id, content: content, trigger: nil))
    }

    @MainActor
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

/// 앱이 화면에 떠 있을 때도 배너가 보이도록 설정
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
