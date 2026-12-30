import FerryKit
import UserNotifications

/// A quiet notification that a review arrived, or could not be saved.
///
/// Provisional permission never asks. The notice goes to Notification Center without a banner or a sound,
/// until the person chooses otherwise there.
enum ReviewArrivalNotice {
    static func post(_ review: ReceivedReview) {
        let content = UNMutableNotificationContent()
        content.title = "Review Received"
        content.body = "\(review.documentName) from \(review.deviceName)"
        post(content, id: review.id.description)
    }

    /// A review was turned away because there is no folder to save it in. One notice stands for all of them.
    static func postNoFolder(deviceName: String) {
        let content = UNMutableNotificationContent()
        content.title = "Choose a Reviews Folder"
        content.body = "A review from \(deviceName) was not saved. Choose a folder in MarkdownFerry, then send it again."
        post(content, id: "no-reviews-folder")
    }

    private static func post(_ content: UNNotificationContent, id: String) {
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .provisional])) == true else { return }
            try? await center.add(request)
        }
    }
}
