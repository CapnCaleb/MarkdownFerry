import FerryKit
import UserNotifications

/// A quiet notification that a review arrived.
///
/// Provisional permission never asks. The notice goes to Notification Center without a banner or a sound,
/// until the person chooses otherwise there.
enum ReviewArrivalNotice {
    static func post(_ review: ReceivedReview) {
        let content = UNMutableNotificationContent()
        content.title = "Review Received"
        content.body = "\(review.documentName) from \(review.deviceName)"
        let request = UNNotificationRequest(identifier: review.id.description, content: content, trigger: nil)
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .provisional])) == true else { return }
            try? await center.add(request)
        }
    }
}
